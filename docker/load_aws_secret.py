"""Read a JSON secret from AWS Secrets Manager and print shell export lines.

Used by docker/entrypoint.sh when AWS_SECRET_ID is set. The secret is a JSON
object whose keys are environment variable names (see aws/secret.example.json).
Credentials come from the container's IAM role; nothing is stored in the image.

Variables already set in the environment are left alone, so a value given in
the task definition or with `docker run -e` wins over the secret.

Only key names are logged (to stderr); values go to stdout for the entrypoint
to `eval`, and never to the log.
"""
import json
import os
import re
import shlex
import sys

_NAME = re.compile(r"^[A-Z_][A-Z0-9_]*$")


def secret_exports(secret_string: str, environ=os.environ) -> list:
    """Turn the secret's JSON into `export KEY=value` lines."""
    data = json.loads(secret_string)
    if not isinstance(data, dict):
        raise ValueError("secret must be a JSON object of KEY: value pairs")
    lines = []
    for key, value in data.items():
        if not _NAME.match(key):
            raise ValueError(f"secret key {key!r} is not a valid environment variable name")
        if key in environ:
            print(f"  [secret] {key}: already set, keeping existing value", file=sys.stderr)
            continue
        lines.append(f"export {key}={shlex.quote(str(value))}")
        print(f"  [secret] {key}: loaded", file=sys.stderr)
    return lines


def main() -> int:
    import boto3

    secret_id = os.environ["AWS_SECRET_ID"]
    region = os.environ.get("AWS_REGION") or os.environ.get("AWS_DEFAULT_REGION")
    client = boto3.client("secretsmanager", region_name=region)
    try:
        resp = client.get_secret_value(SecretId=secret_id)
        lines = secret_exports(resp["SecretString"])
    except Exception as exc:  # message only: never echo the secret itself
        print(f"  [secret] {type(exc).__name__}: {exc}", file=sys.stderr)
        return 1
    print("\n".join(lines))
    return 0


if __name__ == "__main__":
    sys.exit(main())
