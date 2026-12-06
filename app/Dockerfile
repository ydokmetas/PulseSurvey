ARG PYTHON_IMAGE=python:3.13.18-slim-trixie@sha256:168d3a5d10f2152f8e8d77b6843ac82c22a846cfefeef7afdf9aa630404e82a7

FROM ${PYTHON_IMAGE} AS builder
COPY --from=ghcr.io/astral-sh/uv:0.13.13@sha256:b22461f453ec935bce4a4c3f81f6a0b108868936a28d19ba268187a561bb27af /uv /uvx /bin/

WORKDIR /app
ENV UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy

COPY app/pyproject.toml app/uv.lock ./
RUN uv sync --locked --no-install-project --no-dev

FROM builder AS checks
RUN uv pip install --system ruff==0.17.3
ENV PATH="/app/.venv/bin:$PATH" PYTHONDONTWRITEBYTECODE=1
WORKDIR /workspace

FROM ${PYTHON_IMAGE}

# Require Debian security fixes for CVE-2026-107494 and CVE-2026-124851.
RUN apt-get update \
    && apt-get install -y --no-install-recommends --only-upgrade libssl3t64 openssl libzstd1 \
    && for package in libssl3t64 openssl; do \
        version="$(dpkg-query -W -f='${Version}' "$package")"; \
        dpkg --compare-versions "$version" ge '3.5.10-1~deb13u1' || exit 1; \
    done \
    && version="$(dpkg-query -W -f='${Version}' libzstd1)" \
    && dpkg --compare-versions "$version" ge '1.5.7+dfsg-1+deb13u1' \
    && rm -rf /var/lib/apt/lists/*

# Dependencies are installed in the builder; runtime images do not need pip.
RUN python -m pip uninstall --yes pip

WORKDIR /app
RUN useradd -m appuser && chown appuser:appuser /app

COPY --from=builder /app/.venv /app/.venv
COPY --chown=appuser:appuser app/main.py app/migrate.py app/index.html app/manager.html db_config.py ./
ADD --chmod=0444 https://truststore.pki.rds.amazonaws.com/eu-central-1/eu-central-1-bundle.pem /app/rds-ca.pem

ENV PATH="/app/.venv/bin:$PATH"
USER appuser
EXPOSE 8000

CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]
