#!/usr/bin/env bash
# Builds lambda_package.zip with manylinux wheels so native deps
# (cryptography, pyarrow-less snowflake connector) load on AWS Lambda.
#
# Requires Docker OR pip with --platform support. Targets Python 3.12 / x86_64.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
BUILD="$HERE/build"
DIST="$HERE/dist"
rm -rf "$BUILD" "$DIST"
mkdir -p "$BUILD" "$DIST"

pip install \
  --platform manylinux2014_x86_64 \
  --target "$BUILD" \
  --implementation cp \
  --python-version 3.12 \
  --only-binary=:all: --upgrade \
  -r "$HERE/requirements.txt"

cp "$HERE"/src/*.py "$BUILD/"
( cd "$BUILD" && zip -qr "$DIST/lambda_package.zip" . )
echo "Built $DIST/lambda_package.zip"
