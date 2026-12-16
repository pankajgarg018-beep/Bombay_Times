#!/usr/bin/env bash
# Container entrypoint: load secrets (if configured), then run the suite.
# Any arguments are passed to pytest (default from the Dockerfile: --send-email).
set -euo pipefail

if [ -n "${AWS_SECRET_ID:-}" ]; then
    # Prints "export KEY=value" lines; values never go to the log
    if ! exports="$(python /app/docker/load_aws_secret.py)"; then
        echo "ERROR: could not load secret '$AWS_SECRET_ID' from AWS Secrets Manager" >&2
        exit 2
    fi
    eval "$exports"
fi

exec python -m pytest --headless --tb=short "$@"
