import json
import os
import time

import boto3
import pymysql
from botocore.exceptions import BotoCoreError, ClientError

from db_config import connection_options


def get_db_connection():
    return pymysql.connect(**connection_options())


def calculate_sentiment(score: int) -> str:
    if score >= 4:
        return "Positive"
    elif score == 3:
        return "Neutral"
    return "Needs Attention"


def lambda_handler(event, context):
    conn = get_db_connection()
    try:
        with conn.cursor() as cursor:
            for record in event.get("Records", []):
                body = json.loads(record["body"])
                dept = body["department"]
                score = int(body["score"])
                comment = body.get("comment")
                sentiment = calculate_sentiment(score)

                cursor.execute(
                    "INSERT INTO surveys (department, score, sentiment, comment) VALUES (%s, %s, %s, %s)",
                    (dept, score, sentiment, comment),
                )
        conn.commit()
        print(f"Processed {len(event.get('Records', []))} survey(s) into MySQL.")
    finally:
        conn.close()


if __name__ == "__main__":
    sqs_url = os.getenv("SQS_QUEUE_URL")
    endpoint = os.getenv("SQS_ENDPOINT_URL")
    sqs = boto3.client(
        "sqs", region_name=os.getenv("AWS_REGION", "us-east-1"), endpoint_url=endpoint
    )
    print("PulseSurvey local SQS worker started, polling for messages...")

    while True:
        try:
            resp = sqs.receive_message(
                QueueUrl=sqs_url, MaxNumberOfMessages=10, WaitTimeSeconds=5
            )
            messages = resp.get("Messages", [])
            if messages:
                lambda_event = {"Records": [{"body": m["Body"]} for m in messages]}
                lambda_handler(lambda_event, None)
                for m in messages:
                    sqs.delete_message(
                        QueueUrl=sqs_url, ReceiptHandle=m["ReceiptHandle"]
                    )
        except (
            BotoCoreError,
            ClientError,
            pymysql.MySQLError,
            KeyError,
            TypeError,
            ValueError,
            OverflowError,
        ) as e:
            print(f"Worker error: {e}")
            time.sleep(3)
