import os
from pathlib import Path


def _credential(name: str) -> str:
    path = Path(os.environ.get(f"{name}_FILE", f"/run/secrets/{name.lower()}"))
    try:
        value = path.read_text(encoding="utf-8").rstrip("\r\n")
    except FileNotFoundError as exc:
        raise RuntimeError(f"Missing credential file: {path}") from exc
    if not value:
        raise RuntimeError(f"Empty credential file: {path}")
    return value


def connection_options() -> dict:
    options = {
        "host": os.environ["DB_HOST"],
        "user": _credential("DB_USER"),
        "password": _credential("DB_PASSWORD"),
        "database": os.environ["DB_NAME"],
        "port": int(os.getenv("DB_PORT", "3306")),
        "connect_timeout": 5,
        "read_timeout": 10,
        "write_timeout": 10,
    }
    if ca := os.environ.get("DB_SSL_CA"):
        options.update(ssl_ca=ca, ssl_verify_cert=True, ssl_verify_identity=True)
    return options
