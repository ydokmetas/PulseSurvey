#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

printf '\n%s\n' 'Checking Python formatting, lint, and unit tests'
docker compose run --rm --build checks

printf '\n%s\n' 'Validating Compose configuration and building images'
docker compose config --quiet
docker compose build

printf '\n%s\n' 'Scanning the API and worker images'
scan_status=0
docker compose run --rm scan || scan_status=$?

printf '\n%s\n' 'Starting the stack and running the smoke test'
docker compose up -d --wait --wait-timeout 120 --force-recreate api worker
docker compose exec -T api python - < tests/test_local_smoke.py

if [ "$scan_status" -ne 0 ]; then
    printf '\n%s\n' 'The smoke test passed, but the image scan failed.' >&2
fi
exit "$scan_status"
