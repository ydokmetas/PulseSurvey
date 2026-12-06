ARG PYTHON_IMAGE=python:3.13.18-slim-trixie@sha256:168d3a5d10f2152f8e8d77b6843ac82c22a846cfefeef7afdf9aa630404e82a7

FROM ${PYTHON_IMAGE} AS builder
COPY --from=ghcr.io/astral-sh/uv:0.13.13@sha256:b22461f453ec935bce4a4c3f81f6a0b108868936a28d19ba268187a561bb27af /uv /uvx /bin/

WORKDIR /worker
ENV UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy

COPY worker/pyproject.toml worker/uv.lock ./
RUN uv sync --locked --no-install-project --no-dev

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

WORKDIR /worker
RUN useradd -m workeruser && chown workeruser:workeruser /worker

COPY --from=builder /worker/.venv /worker/.venv
COPY --chown=workeruser:workeruser worker/handler.py db_config.py ./

ENV PATH="/worker/.venv/bin:$PATH"
USER workeruser

CMD ["python", "-u", "handler.py"]
