import json
import os
from functools import cache
from pathlib import Path

import boto3


def _credential(name: str) -> str:
    path = Path(os.environ.get(f"{name}_FILE", f"/run/secrets/{name.lower()}"))
    try:
        value = path.read_text(encoding="utf-8").rstrip("\r\n")
    except FileNotFoundError as exc:
        raise RuntimeError(f"Missing credential file: {path}") from exc
    if not value:
        raise RuntimeError(f"Empty credential file: {path}")
    return value


@cache
def _secrets_manager_client():
    return boto3.client("secretsmanager")


def connection_options() -> dict:
    if secret_arn := os.getenv("DB_SECRET_ARN"):
        secret = _secrets_manager_client().get_secret_value(SecretId=secret_arn)
        credentials = json.loads(secret["SecretString"])
        user, password = credentials["username"], credentials["password"]
    else:
        user, password = _credential("DB_USER"), _credential("DB_PASSWORD")

    options = {
        "host": os.environ["DB_HOST"],
        "user": user,
        "password": password,
        "database": os.environ["DB_NAME"],
        "port": int(os.getenv("DB_PORT", "3306")),
        "connect_timeout": 5,
        "read_timeout": 10,
        "write_timeout": 10,
    }
    if ca := os.environ.get("DB_SSL_CA"):
        options.update(ssl_ca=ca, ssl_verify_cert=True, ssl_verify_identity=True)
    return options
