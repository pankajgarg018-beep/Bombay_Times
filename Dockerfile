# Bombay Times automation suite: runs the full test suite headless once and
# emails the report, then exits. Schedule it (e.g. EventBridge -> ECS task)
# rather than keeping it running. See aws/README.md.
#
# Build:  docker build -t bombaytimes-tests .
# Run:    docker run --rm --env-file .env bombaytimes-tests
FROM python:3.14-slim-bookworm

ENV PYTHONUNBUFFERED=1 \
    PYTHONIOENCODING=utf-8 \
    PYTHONUTF8=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PLAYWRIGHT_BROWSERS_PATH=/ms-playwright \
    TZ=Asia/Kolkata

WORKDIR /app

# Dependencies first, so code changes don't reinstall Chromium
COPY requirements.txt requirements-docker.txt ./
RUN apt-get update \
 && apt-get install -y --no-install-recommends tzdata \
 && pip install -r requirements.txt -r requirements-docker.txt \
 && playwright install --with-deps chromium \
 && rm -rf /var/lib/apt/lists/*

COPY . .
RUN sed -i 's/\r$//' docker/entrypoint.sh \
 && chmod +x docker/entrypoint.sh \
 && useradd --create-home --uid 10001 bt \
 && mkdir -p reports \
 && chown -R bt:bt /app

USER bt

ENTRYPOINT ["/app/docker/entrypoint.sh"]
# Default: full suite + email. Override to run something else, e.g.
#   docker run --rm --env-file .env bombaytimes-tests tests/test_bombaytimes_flow.py::test_search_flow
CMD ["--send-email"]
