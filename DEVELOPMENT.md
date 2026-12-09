# Local Development

You’ll run PulseSurvey, submit a survey, and see the result on the manager dashboard. You only need a running Docker engine with Docker Compose. Run the commands from the repository root.

On Windows, use WSL2 with Docker Desktop’s WSL integration enabled so commands like `chmod` and `id` use Linux permissions and user IDs.

## Run PulseSurvey for the first time

### Set up your local passwords

If you already have a `.env` file, keep it. Otherwise, create it from the example.

```sh
cp .env.example .env
chmod 600 .env
```

Open `.env` and fill in `MYSQL_ROOT_PASSWORD` and `DB_PASSWORD` with two different strong passwords. If you have OpenSSL, run `openssl rand -hex 32` once for each password. The sample `DB_USER` works with a fresh database. Git ignores `.env`, so only the example belongs in the repo.

Compose reads the credentials from `.env` and gives the containers secret files to read. The database address and other service settings are already in `docker-compose.yml`.

### Start the stack and submit a survey

```sh
docker compose up --build -d
docker compose ps -a
```

The `migrate` and `queue-init` jobs create the database table and local queue. Both should show `Exited (0)`. That means they finished successfully. The API and worker start after those jobs finish.

1. Open the employee survey, pick a department, and submit a score of **5**. [Employee survey](http://localhost:8000/user)
2. Open the manager dashboard and click **Refresh Summary**. Give the worker a moment to save the response. If this is the department’s only response, the dashboard shows **100.0% Positive**. [Manager dashboard](http://localhost:8000/manager)

## Make a change and try it

```mermaid
flowchart TD
    A["Edit and save"] --> B{"Is Watch running?"}
    B -->|Yes| C["Watch applies the change"]
    B -->|No| D["Rebuild the affected service"]
    C --> E["Try the change"]
    D --> E
    E -->|Keep working| A
    E -->|Ready to push| F["Run the pre-push script"]
    F -->|A check fails| A
    F -->|Checks pass| G["Review your diff and push"]
```

### Let Compose Watch apply edits

Run this in a dedicated terminal with Docker Compose 2.23.0 or newer. [Compose Watch documentation](https://docs.docker.com/compose/how-tos/file-watch/)

```sh
docker compose watch
```

| When you edit | What happens |
| --- | --- |
| `app/index.html` or `app/manager.html` | Watch copies the page into the API container. Refresh the browser to see the change. |
| `app/main.py` or `worker/handler.py` | Watch copies the file and restarts that service. |
| `db_config.py` | Watch copies the file and restarts both services. |
| A service’s Dockerfile, `pyproject.toml`, or `uv.lock` | Watch rebuilds and replaces that service. |

Press **Ctrl+C** to stop Watch before running the pre-push checks. Also stop Watch before applying changes to `docker-compose.yml` or `app/migrate.py`, then run `docker compose up --build -d`.

### Rebuild manually

If Watch is off, rerun the command that matches your change. There’s no need to stop the stack first.

| What changed | Command |
| --- | --- |
| API or HTML | `docker compose up --build -d api` |
| Worker | `docker compose up --build -d worker` |
| Shared code, migration, or Compose settings | `docker compose up --build -d` |

Docker reuses the parts of the build that are still current. When you’re done for the day, `docker compose down` stops the stack and keeps your local survey responses.

## Before you push

```sh
./scripts/pre-push.sh
```

This runs formatting and lint checks, unit tests, image builds and scans, and a smoke test. The smoke test still runs if Trivy fails, and the script reports failure at the end. The stack stays running. For UI changes, also repeat the browser walkthrough above.

### Rerun formatting, lint, or unit tests

```sh
docker compose run --rm --build checks
```

For unit tests alone, use:

```sh
docker compose run --rm --build checks python -m unittest discover -s tests/unit -v
```

The checks container sees your current source and test files through bind mounts. When Ruff reports formatting differences, use the existing checks image to format the files on your machine, then rerun the checks.

```sh
docker compose run --rm --user "$(id -u):$(id -g)" checks ruff format --no-cache app worker db_config.py tests
docker compose run --rm checks
```

### Rerun the build and image scan

```sh
docker compose config --quiet
docker compose build
docker compose run --rm scan
```

If both application images already include your latest changes, skip the build. Trivy reads both local images through the Docker socket, caches its vulnerability database, and reports failure for high or critical findings. [Trivy container documentation](https://www.trivy.dev/docs/latest/getting-started/installation/)

### Rerun the smoke test

```sh
docker compose up -d --wait --wait-timeout 120 --force-recreate api worker
docker compose exec -T api python - < tests/test_local_smoke.py
```

Compose recreates the API and worker from the built images and waits for the API health check, which also checks MySQL. The test submits a synthetic score of 5 and waits up to 30 seconds for a positive response to appear on the dashboard. A passing test deletes its own response. A failed or interrupted test may leave a row for debugging.

## On GitHub

Every pull request reports **Verify PulseSurvey**. The
[workflow](.github/workflows/ci.yml) selects checks based on the files changed.
Terraform changes run formatting and validate both Terraform roots without
AWS credentials. App changes run the following checks:

1. Check Python formatting and lint with Ruff, then run the unit tests.
2. Build both application images and scan them with Trivy. High or critical
   findings with a published fix fail CI.
3. Start Compose with temporary database credentials, check `/health`, then
   run the survey smoke test.

Find the results in the pull request’s **Checks** tab. Use the commands above
to reproduce a failure locally. To match the CI scan policy, run
`docker compose run --rm -e TRIVY_IGNORE_UNFIXED=true scan`. The regular local
scan includes findings that have no published fix.

## Deploy to AWS from your machine

Run these commands from the repository root. You’ll need AWS CLI 2.32.0 or
newer, Terraform 1.15.8 (the version used in CI), Docker with Linux Arm64
build support, `uv`, `jq`, `curl`, and `python3`. The S3 state bucket
configured in `terraform/backend.tf` must already exist. Use an AWS identity
with access to that bucket and permission to manage the app stack.

### Sign in and initialize Terraform

```sh
export AWS_REGION=eu-central-1
aws login --region eu-central-1
aws sts get-caller-identity
terraform -chdir=terraform init -lockfile=readonly
```

Complete the browser sign-in and confirm the caller is in the AWS account
that owns the PulseSurvey stack. If you use a named AWS profile, set
`AWS_PROFILE` before running the commands. If your session expires, run
`aws login` again. [AWS CLI sign-in guide](https://docs.aws.amazon.com/signin/latest/userguide/command-line-sign-in.html)

### Build and deploy

Deploy from a clean checkout of the commit you want to release. The script
tags the API image with that commit’s SHA and reuses the image if it already
exists in ECR.

Start Docker Desktop or your Docker engine before a first deploy or a deploy
of a commit that needs a new image. The deploy script checks that Docker
responds before creating a fresh stack and before building a missing image.

```sh
sh scripts/build-lambda-worker.sh
bash scripts/deploy-aws.sh
```

The script applies the Terraform stack, publishes the API image as needed,
runs the database migration before the first ECS startup, and tests that a
survey reaches the dashboard. It prints the public app URL when it finishes.
Open `/user` for the survey or `/manager` for the dashboard.

If a first deploy stops after Terraform prints the URL, the endpoint can
return HTTP `503` until an ECS task is healthy. If Docker failed, start it
and rerun `bash scripts/deploy-aws.sh` from the same checkout. Terraform
reuses the resources already in state.

### Check API autoscaling

In the Frankfurt ECS console, open **Clusters → pulsesurvey → pulsesurvey-api →
Service auto scaling** to see the scaling policy and its activity. ECS runs
between two and six API tasks by default. The policy targets an average of
600 ALB requests per task per minute as a starting point for load testing.
Tune `api_max_task_count` and `api_requests_per_task_per_minute` in Terraform
after measuring the API under load.

### Check which ECS task handled a survey

In the Frankfurt AWS Console, open **ECS → Clusters → pulsesurvey →
pulsesurvey-api → Tasks**. Confirm that two tasks are running and check their
Availability Zones. In **EC2 → Target Groups → pulsesurvey-api → Targets**,
confirm that both targets are healthy.

Submit several test surveys, then open **CloudWatch → Logs → Log groups →
/ecs/pulsesurvey-api**. Each `api/api/<task-id>` stream belongs to one task.
Look for successful `POST /survey` requests in both streams. The load balancer
shares traffic across healthy targets, so consecutive submissions can reach
the same task.

### Find bottlenecks in AWS

Terraform creates the [PulseSurvey CloudWatch dashboard](https://eu-central-1.console.aws.amazon.com/cloudwatch/home?region=eu-central-1#dashboards/dashboard/pulsesurvey) with the app stack. For a load test, select the test’s time range and keep the one-minute resolution.

| Where | What to watch | Main fix |
| --- | --- | --- |
| API Gateway | **4xx and 5xx**. Check access logs for the exact count of HTTP `429` responses. | Check the Frankfurt throttling quota and request an increase if needed. |
| ECS API | **ALB requests per task**, **ALB p95 response time**, and **ECS CPU and memory utilization**. | Measure capacity per task, tune the autoscaling ceiling, and start extra tasks before a planned spike. |
| SQS and Lambda | **Oldest message age**, **visible backlog**, and **Lambda errors and throttles**. | Batch database writes and tune Lambda concurrency so the queue drains without overwhelming MySQL. |
| RDS MySQL | **Write latency**, **database connections**, and **CPU utilization**. | Use multi-row inserts, cap concurrent writers, and resize the database if it remains saturated. |
| Manager dashboard | **p95 response latency for `GET /dashboard`** in API Gateway access logs. The ALB p95 widget covers all routes. | Maintain per-department totals if aggregating raw responses becomes slow. |

For route-level detail, open **CloudWatch → Logs Insights**, select
`/aws/apigateway/pulsesurvey`, and run this query. It shows accepted
submissions (`POST /survey`, HTTP `202`), throttles (`429`), and dashboard
latency in milliseconds.

```text
filter routeKey = "POST /survey" or routeKey = "GET /dashboard"
| stats count(*) as requests, pct(responseLatency, 95) as p95_ms by bin(1m), routeKey, status
```

### Tear down the AWS stack

Sign in and initialize Terraform as shown above if you’re in a fresh checkout
or shell. **Teardown deletes the RDS database and all AWS survey responses
without a final snapshot.** It also deletes the app’s ECR images. The S3 state
bucket is managed separately.

```sh
sh scripts/build-lambda-worker.sh
terraform -chdir=terraform destroy -lock-timeout=5m
```

Building the Lambda ZIP gives Terraform the file it needs to evaluate the
configuration. Review the destroy plan and type `yes` only if you want to
delete those resources. Then check that app state is empty.

```sh
terraform -chdir=terraform state list
```

## Troubleshooting

| What you see | What to check |
| --- | --- |
| The stack won’t start | Run `docker compose ps -a` and `docker compose logs mysql migrate localstack queue-init`. Check whether another process is using port `8000` or `3306`. |
| MySQL rejects the password | Make sure `.env` matches the accounts in your existing database. Editing `.env` alone doesn’t change those accounts. |
| The survey is accepted but stays off the dashboard | Run `docker compose logs --tail=80 api worker localstack` to check the queue and worker. |

### Reset the local database

Use this only if you can discard the local data. The `-v` flag deletes the project’s volumes, including all local survey responses and the Trivy cache. MySQL starts from scratch with the current `.env`.

```sh
docker compose down -v
docker compose up --build -d
```

### Remove rows left by failed smoke tests

Connect to the running local database. Use your `DB_USER` if it differs from `pulsesurvey`, and enter `DB_PASSWORD` when prompted.

```sh
docker compose exec mysql mysql -u pulsesurvey -p pulsesurvey_db
```

Preview the matching rows first.

```sql
SELECT id, department, created_at
FROM surveys
WHERE REGEXP_LIKE(department, '^Smoke-test-[0-9a-f]{32}$', 'c');
```

If they’re all test rows, delete them.

```sql
DELETE FROM surveys
WHERE REGEXP_LIKE(department, '^Smoke-test-[0-9a-f]{32}$', 'c');
```

## Maintenance

### Update pinned build images

The API and worker Dockerfiles use the same Python and uv image digests. To update a pin:

1. Choose the new tag and run `docker buildx imagetools inspect IMAGE:TAG`.
2. Copy the top-level digest so Docker can still select the image for each supported architecture.
3. Update the tag and digest in both Dockerfiles, then run `./scripts/pre-push.sh`.

The Docker builds still fetch Debian security packages from APT.
