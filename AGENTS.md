# Repository Guidelines

## Project Structure

`app/main.py` defines the FastAPI routes and survey validation. The employee survey is in `app/index.html`, and the manager dashboard is in `app/manager.html`. Both pages use inline CSS and JavaScript. `app/migrate.py` creates the MySQL schema, `db_config.py` reads database credentials, and `worker/handler.py` processes SQS messages. Each Python service has its own Dockerfile and dependency lockfile. Unit tests live in `tests/unit/`, and `tests/test_local_smoke.py` exercises the running stack.

## Build and Local Development

Run commands from the repository root. Copy `.env.example` to `.env` and fill in the local passwords before the first start. Keep `.env` out of Git. See `DEVELOPMENT.md` for the full workflow.

- `docker compose up --build -d` starts the stack. Open `/user` or `/manager` at `http://localhost:8000`.
- `docker compose watch` syncs HTML and syncs and restarts services on Python edits. For manual rebuilds, append `api` or `worker` to the startup command.
- `docker compose logs -f api worker` follows service logs. `docker compose down` stops the stack and preserves the MySQL volume.

## Coding Style

Use four-space indentation in Python, `snake_case` for functions and variables, `PascalCase` for classes such as `SurveyInput`, and uppercase names for module-level constants. Match the surrounding style in the inline CSS and JavaScript. Keep API payload changes aligned with the worker’s message handling. Use Ruff to check Python formatting and linting. See `DEVELOPMENT.md` for the pre-push commands.

## Testing

Before pushing, run `./scripts/pre-push.sh` for Ruff, unit tests, image builds and scans, and the smoke test. See `DEVELOPMENT.md` for individual commands and the UI walkthrough.

## Commits and Pull Requests

Use short, imperative commit subjects, such as `Validate survey scores`. In the PR, summarize the change and describe how you verified it. Link the related issue when available and include screenshots for visible UI changes.
