# PulseSurvey

## Run locally

See [Local Development](DEVELOPMENT.md) for setup, the survey walkthrough, and the smoke test to run before pushing changes.

## Deploying the services

The Compose file is for local development. For a deployed environment:

- Provision the database accounts and grants separately. Mount credentials
  from your deployment platform's secret store and point `DB_USER_FILE`
  and `DB_PASSWORD_FILE` to them. Set `DB_HOST`, `DB_NAME`, and, if needed,
  `DB_PORT`. Set `DB_SSL_CA` to your database CA bundle to enable
  certificate and hostname verification, and require TLS on the database.
- Set `SQS_QUEUE_URL` and `AWS_REGION`. With Amazon SQS, leave
  `SQS_ENDPOINT_URL` unset and use workload roles. Grant the API
  `sqs:SendMessage` and the polling worker `sqs:ReceiveMessage` and
  `sqs:DeleteMessage` on the specific queue. The placeholder signing
  credentials in Compose are for LocalStack.
- Put the API behind an HTTPS ingress with manager authorization for **both**
  `/manager` and `/dashboard`, and rate-limit survey submissions. Keep
  the service inaccessible except through that ingress. The application
  currently serves the manager routes without application-level authentication.
- Set a dead-letter queue and monitor worker errors. If duplicate responses
  affect reporting, add a stable message identifier and a database uniqueness
  constraint before relying on exactly-once counts.
