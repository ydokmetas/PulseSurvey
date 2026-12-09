#!/usr/bin/env bash
set -euo pipefail
umask 077

cd "$(dirname "$0")/.."
tf=(terraform -chdir=terraform)
work_dir=$(mktemp -d)
trap 'rm -rf "$work_dir"' EXIT

require_docker() {
    if ! command -v docker >/dev/null; then
        echo "Docker is required to build and push the API image. Install Docker and rerun this script." >&2
        return 1
    fi
    if ! docker info >/dev/null; then
        echo "Docker is installed but its engine is unreachable. Start Docker Desktop or your Docker engine, wait until it is ready, then rerun this script." >&2
        return 1
    fi
}

apply_stack() {
    "${tf[@]}" plan -input=false -lock-timeout=5m -out="$work_dir/deploy.tfplan" "$@"
    "${tf[@]}" apply -input=false -lock-timeout=5m "$work_dir/deploy.tfplan"
}

run_api_task() {
    local overrides task_arn result
    overrides=$(jq -cn --args '$ARGS.positional | {containerOverrides: [{name: "api", command: .}]}' -- "$@")
    result=$(aws ecs run-task --cluster "$cluster" --launch-type FARGATE --platform-version 1.4.0 \
        --task-definition "$task_definition" --network-configuration "$network" \
        --overrides "$overrides" --output json)
    if ! task_arn=$(jq -er 'select(.failures | length == 0) | .tasks[0].taskArn // empty' <<< "$result"); then
        jq '.failures' <<< "$result" >&2
        return 1
    fi

    aws ecs wait tasks-stopped --cluster "$cluster" --tasks "$task_arn"
    result=$(aws ecs describe-tasks --cluster "$cluster" --tasks "$task_arn" --output json)
    if ! jq -e '[.tasks[].containers[] | select(.name == "api") | .exitCode] == [0]' <<< "$result" >/dev/null; then
        jq '.tasks[] | {taskArn, stoppedReason, containers: [.containers[] | {name, exitCode, reason}]}' <<< "$result" >&2
        return 1
    fi
}

stack=$("${tf[@]}" output -json)
desired_count=$(jq -r '.ecs_release.value.desired_count // 0' <<< "$stack")
if [[ $(jq -r '.api_repository_url.value // empty' <<< "$stack") == "" ]]; then
    require_docker
    apply_stack
fi

repository=$("${tf[@]}" output -raw api_repository_url)
repository_name=${repository#*/}
image_tag=$(git rev-parse HEAD)
image_error="$work_dir/ecr-error"
if ! digest=$(aws ecr describe-images --repository-name "$repository_name" \
    --image-ids "imageTag=$image_tag" --query 'imageDetails[0].imageDigest' --output text 2>"$image_error"); then
    if ! grep -q '(ImageNotFoundException)' "$image_error"; then
        cat "$image_error" >&2
        exit 1
    fi
    require_docker
    aws ecr get-login-password | docker login --username AWS --password-stdin "${repository%%/*}"
    docker build --platform linux/arm64 --file app/Dockerfile --tag "$repository:$image_tag" .
    docker push "$repository:$image_tag"
    digest=$(aws ecr describe-images --repository-name "$repository_name" \
        --image-ids "imageTag=$image_tag" --query 'imageDetails[0].imageDigest' --output text)
fi

if [[ ! "$digest" =~ ^sha256:[a-f0-9]{64}$ ]]; then
    printf 'ECR did not return an image digest for %s\n' "$image_tag" >&2
    exit 1
fi

if [[ "$desired_count" == 0 ]]; then
    apply_stack -var="api_image_digest=$digest" -var="api_desired_count=0"
fi

release=$("${tf[@]}" output -json ecs_release)
cluster=$(jq -er .cluster_arn <<< "$release")
network=$(jq -ec .network_configuration <<< "$release")
if [[ "$desired_count" == 0 ]]; then
    task_definition=$(jq -er .task_definition_arn <<< "$release")
    run_api_task python migrate.py
fi

apply_stack -var="api_image_digest=$digest" -var="api_desired_count=2"
release=$("${tf[@]}" output -json ecs_release)
task_definition=$(jq -er .task_definition_arn <<< "$release")
service=$(jq -er .service_name <<< "$release")
aws ecs describe-services --cluster "$cluster" --services "$service" --output json |
    jq -e --arg revision "$task_definition" '
      any(.services[]; .taskDefinition == $revision and .runningCount == .desiredCount
        and any(.deployments[]; .status == "PRIMARY" and .taskDefinition == $revision
          and .rolloutState == "COMPLETED"))
    ' >/dev/null || { echo "ECS did not complete the requested rollout." >&2; exit 1; }

app_url=$("${tf[@]}" output -raw app_url)
curl --fail --silent --show-error --retry 12 --retry-all-errors --retry-delay 5 --max-time 5 "$app_url/health" >/dev/null
department=$(python3 -c 'from uuid import uuid4; print(f"Smoke-test-{uuid4().hex}")')
PULSESURVEY_SMOKE_URL="$app_url" PULSESURVEY_SMOKE_DEPARTMENT="$department" python3 tests/test_local_smoke.py
run_api_task python -c '
import sys
import pymysql
from db_config import connection_options
with pymysql.connect(**connection_options()) as conn, conn.cursor() as cursor:
    cursor.execute("DELETE FROM surveys WHERE department = %s", (sys.argv[1],))
    conn.commit()
' "$department"

printf 'PulseSurvey is available at %s\n' "$app_url"
