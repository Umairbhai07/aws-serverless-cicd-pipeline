"""HTTP entry point for the pulse-api service.

The same container image runs locally, on AWS Lambda (through the Lambda Web
Adapter) and on Kubernetes. All runtime settings come from environment
variables, so nothing in the image is environment-specific.
"""

from __future__ import annotations

import logging
import os
import socket
import time
from datetime import UTC, datetime

from flask import Flask, jsonify

START_TIME = time.monotonic()


def create_app() -> Flask:
    """Build and configure the Flask application."""
    app = Flask(__name__)

    logging.basicConfig(
        level=os.getenv("LOG_LEVEL", "INFO").upper(),
        format="%(asctime)s %(levelname)s %(name)s %(message)s",
    )

    service = os.getenv("SERVICE_NAME", "pulse-api")
    version = os.getenv("APP_VERSION", "dev")
    environment = os.getenv("APP_ENV", "local")
    greeting = os.getenv("GREETING", "pulse-api is running")

    @app.get("/")
    def index():
        return jsonify(
            service=service,
            message=greeting,
            version=version,
            environment=environment,
            host=socket.gethostname(),
            time=datetime.now(UTC).isoformat(timespec="seconds"),
        )

    @app.get("/health")
    def health():
        """Liveness/readiness probe used by Docker, Lambda and Kubernetes."""
        return jsonify(status="ok")

    @app.get("/version")
    def version_info():
        return jsonify(
            version=version,
            uptime_seconds=round(time.monotonic() - START_TIME, 1),
        )

    @app.errorhandler(404)
    def not_found(_error):
        return jsonify(error="not found"), 404

    return app


app = create_app()

if __name__ == "__main__":  # pragma: no cover - local debugging only
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "8080")))  # noqa: S104
