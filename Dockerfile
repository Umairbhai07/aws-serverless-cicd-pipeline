# syntax=docker/dockerfile:1
#
# Multi-stage build:
#   build   - installs dependencies into a virtualenv
#   app     - small runtime image, non-root user
#   lambda  - app + AWS Lambda Web Adapter (used by the deploy pipeline)
#   runtime - default target for local runs and Kubernetes

ARG PYTHON_VERSION=3.13

FROM python:${PYTHON_VERSION}-slim AS build
ENV PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1
WORKDIR /build
COPY app/requirements.txt .
RUN python -m venv /opt/venv \
    && /opt/venv/bin/pip install -r requirements.txt

FROM python:${PYTHON_VERSION}-slim AS app
ARG APP_VERSION=dev
ENV PATH="/opt/venv/bin:${PATH}" \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PORT=8080 \
    APP_VERSION=${APP_VERSION}
RUN groupadd --system --gid 10001 app \
    && useradd --system --uid 10001 --gid app --no-create-home --shell /usr/sbin/nologin app
WORKDIR /srv
COPY --from=build /opt/venv /opt/venv
COPY app/ ./app/
USER 10001
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8080/health', timeout=2)"]
CMD ["gunicorn", "--config", "app/gunicorn.conf.py", "app.main:app"]

# Lambda: the adapter runs as a Lambda extension and forwards events to gunicorn.
FROM app AS lambda
COPY --from=public.ecr.aws/awsguru/aws-lambda-adapter:1.1.0 /lambda-adapter /opt/extensions/lambda-adapter
ENV AWS_LWA_READINESS_CHECK_PATH=/health \
    WEB_CONCURRENCY=1

FROM app AS runtime
