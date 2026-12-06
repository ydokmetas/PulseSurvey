# PulseSurvey

## Local architecture

```mermaid
flowchart LR
    SurveyTaker["Survey taker"] -->|Submit survey| LocalAPI
    Manager["Manager"] -->|View dashboard| LocalAPI
    subgraph Compose["Docker Compose"]
        LocalAPI["FastAPI container"]
        LocalQueue["LocalStack SQS queue"]
        LocalWorker["Worker container"]
        LocalDB["MySQL container"]
        LocalAPI -->|Enqueue| LocalQueue
        LocalWorker -->|Poll for surveys| LocalQueue
        LocalWorker -->|Save responses| LocalDB
        LocalAPI -->|Read dashboard totals| LocalDB
    end
```

## AWS cloud architecture

The planned deployment runs in Frankfurt (`eu-central-1`).

```mermaid
flowchart LR
    SurveyTaker["Survey taker"] -->|Submit survey| Gateway
    Manager["Manager"] -->|View dashboard| Gateway
    Gateway["API Gateway HTTPS endpoint"] -->|VPC link| LoadBalancer
    subgraph VPC["Private subnets"]
        LoadBalancer["Internal Application Load Balancer"] --> CloudAPI["FastAPI on ECS Fargate"]
        Lambda["Lambda worker"] -->|Save responses| CloudDB["RDS MySQL"]
        CloudAPI -->|Read dashboard totals| CloudDB
    end
    CloudAPI -->|Enqueue through a VPC endpoint| CloudQueue["Amazon SQS"]
    CloudQueue -->|Trigger processing| Lambda
```

GitHub Actions will build and push the API image to ECR and package the worker for Lambda. Terraform manages the AWS infrastructure and stores its state in a private S3 bucket.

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
