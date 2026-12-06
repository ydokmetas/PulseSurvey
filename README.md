# PulseSurvey

PulseSurvey collects quick employee engagement feedback and gives managers a department-level view of the responses.

## Features

- **Employee survey** (`/user`). Choose a department, give an engagement score from 1 to 5, and optionally leave a short note.
- **Manager dashboard** (`/manager`). Refresh the summary to see response counts, average scores, and the share of positive, neutral, and needs-attention responses for each department.

Both pages are open to anyone with the demo URL.

## Wireframes

![Employee survey with department, score, and optional note fields beside a manager dashboard with sample department summaries](docs/images/survey-wireframes.png)

## How it works

1. The browser sends the response to FastAPI. The API validates it, adds it to SQS, and returns HTTP `202 Accepted`.
2. The worker classifies the score and saves the response in MySQL. Scores of 4–5 are positive, 3 is neutral, and 1–2 need attention.
3. The dashboard reads department totals from MySQL. Refresh once the worker has processed the response.

## Local architecture

Docker Compose runs FastAPI, LocalStack, the polling worker, and MySQL. FastAPI serves both browser pages.

```mermaid
flowchart LR
    Browser["Survey taker and manager"] --> API
    subgraph Local["Docker Compose"]
        API["FastAPI"]
        Queue["SQS via LocalStack"]
        Worker["Python worker"]
        DB[("MySQL")]
        API -->|Enqueue response| Queue
        Queue -->|Worker polls| Worker
        Worker -->|Save responses| DB
        API -->|Read department totals| DB
    end
```

## AWS architecture

![AWS Frankfurt architecture. Browsers reach API Gateway over HTTPS, then an internal Application Load Balancer and ECS Fargate via a VPC link. ECS enqueues surveys in SQS through a VPC endpoint. SQS triggers Lambda, which writes to RDS MySQL. ECS reads dashboard totals from RDS.](docs/images/aws-architecture.png)

The load balancer, Fargate tasks, Lambda’s VPC connections, and RDS use private subnets. The AWS diagram uses [official AWS architecture icons](https://aws.amazon.com/architecture/icons/).

Deploy from your machine. The release script pushes the API image to Amazon ECR and looks up its digest. Terraform registers a task definition pinned to that digest and updates the ECS service. ECS then replaces the running tasks with the new revision. Terraform stores its state in a private S3 bucket.

## Run PulseSurvey

See the [development guide](DEVELOPMENT.md) for Docker Compose setup, testing, and local commands to deploy or tear down the AWS stack.
