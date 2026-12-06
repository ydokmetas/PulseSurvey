#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
artifact_dir="$(pwd)/terraform/.artifacts"
build_dir="$(mktemp -d)"
trap 'rm -rf "$build_dir"' EXIT

uv export --project worker --locked --no-dev --no-emit-project \
    --output-file "$build_dir/requirements.txt" --quiet
uv pip install --target "$build_dir/package" --python-version 3.13 \
    --python-platform aarch64-manylinux_2_34 --only-binary :all: \
    --require-hashes -r "$build_dir/requirements.txt"
cp worker/handler.py db_config.py "$build_dir/package/"
curl --fail --silent --show-error --location \
    https://truststore.pki.rds.amazonaws.com/eu-central-1/eu-central-1-bundle.pem \
    --output "$build_dir/package/rds-ca.pem"

mkdir -p "$artifact_dir"
python3 - "$build_dir/package" "$artifact_dir/lambda-worker.zip" <<'PY'
import sys
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

package = Path(sys.argv[1])
with ZipFile(sys.argv[2], mode="w", compression=ZIP_DEFLATED) as archive:
    for path in sorted(package.rglob("*")):
        if path.is_file() and "__pycache__" not in path.parts:
            archive.writestr(
                path.relative_to(package).as_posix(), path.read_bytes()
            )
PY
