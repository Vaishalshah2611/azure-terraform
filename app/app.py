
"""
OpsFabric Azure Demo App

A minimal Flask app that simulates a real service.
Sends telemetry (requests, exceptions, traces) to Azure Application Insights.

Endpoints:
  GET /health        — health check
  GET /orders        — normal request with INFO logs
  GET /crash         — raises an exception (generates AppExceptions entries)
  GET /slow          — simulates latency (2-5s)
  GET /load          — generates a burst of logs + errors in one call
  GET /status        — shows current app state
"""

import logging
import os
import random
import time

from flask import Flask, jsonify

app = Flask(__name__)

# ---------------------------------------------------------------------------
# Application Insights setup
# ---------------------------------------------------------------------------

connection_string = os.environ.get("APPLICATIONINSIGHTS_CONNECTION_STRING", "")

if connection_string:
    from opencensus.ext.azure.log_exporter import AzureLogHandler
    from opencensus.ext.azure.trace_exporter import AzureExporter
    from opencensus.ext.flask.flask_middleware import FlaskMiddleware
    from opencensus.trace.samplers import ProbabilitySampler

    # Automatic request tracing — populates AppRequests table
    FlaskMiddleware(
        app,
        exporter=AzureExporter(connection_string=connection_string),
        sampler=ProbabilitySampler(rate=1.0),
    )

    # Custom log handler — populates AppTraces + AppExceptions tables
    azure_handler = AzureLogHandler(connection_string=connection_string)
    azure_handler.setLevel(logging.DEBUG)
    logging.getLogger().addHandler(azure_handler)

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(message)s")
logger = logging.getLogger("demoapp")

# ---------------------------------------------------------------------------
# Request counter (in-memory, for /status)
# ---------------------------------------------------------------------------

_counters = {"requests": 0, "errors": 0, "slow": 0}


# ---------------------------------------------------------------------------
# Routes
# ---------------------------------------------------------------------------


@app.route("/health")
def health():
    return jsonify({"status": "ok", "service": "demoapp", "env": os.environ.get("APP_ENV", "unknown")})


@app.route("/orders")
def orders():
    _counters["requests"] += 1
    order_id = random.randint(1000, 9999)
    logger.info("Processing order request", extra={"custom_dimensions": {"order_id": order_id, "endpoint": "/orders"}})
    time.sleep(random.uniform(0.01, 0.15))
    return jsonify({
        "orders": [
            {"id": order_id, "status": "shipped", "total": round(random.uniform(10, 500), 2)},
            {"id": order_id + 1, "status": "pending", "total": round(random.uniform(10, 200), 2)},
        ]
    })


def simulate_db_connection(max_retries=3, delay=2, failure_rate=0.8):
    """
    Simulates an attempt to connect to a database, with retries.
    """
    for attempt in range(max_retries):
        logger.info(f"Attempting to connect to the database (attempt {attempt + 1}/{max_retries})...")
        if random.random() < failure_rate:
            logger.warning(f"Connection attempt {attempt + 1} failed. Retrying in {delay}s...")
            time.sleep(delay)
        else:
            logger.info("Database connection successful!")
            return True  # Connection succeeded

    logger.error("All database connection attempts failed.")
    return False # Connection failed after all retries


@app.route("/crash")
def crash():
    _counters["requests"] += 1

    if simulate_db_connection():
        # Simulate that sometimes the connection recovers after retries
        return jsonify({"message": "Database connection recovered after retries."}), 200
    else:
        _counters["errors"] += 1
        logger.error("Crash endpoint triggered — simulating application error after retries")
        try:
            raise ValueError("Database connection failed: timeout after multiple retries connecting to orders-db.internal")
        except ValueError:
            logger.exception(
                "Unhandled exception in /crash after retries",
                extra={"custom_dimensions": {"endpoint": "/crash", "severity": "critical", "retries": 3}},
            )
            return jsonify({"error": "Internal server error", "detail": "Database connection failed after retries"}), 500


@app.route("/slow")
def slow():
    _counters["requests"] += 1
    _counters["slow"] += 1
    delay = random.uniform(2.0, 5.0)
    logger.warning(
        f"Slow response — sleeping {delay:.1f}s",
        extra={"custom_dimensions": {"endpoint": "/slow", "delay_seconds": round(delay, 2)}},
    )
    time.sleep(delay)
    return jsonify({"message": "slow response completed", "delay_seconds": round(delay, 2)})


@app.route("/load")
def load():
    """
    Generates a burst of log entries — useful for triggering the exception alert rule.
    Fires 5 INFO logs + 5 ERROR logs in a single request.
    """
    _counters["requests"] += 1
    logger.info("Load test started — generating log burst")

    for i in range(5):
        logger.info(
            f"Load test INFO {i + 1}/5 — normal processing",
            extra={"custom_dimensions": {"endpoint": "/load", "iteration": i + 1}},
        )

    errors_generated = 0
    for i in range(5):
        _counters["errors"] += 1
        errors_generated += 1
        try:
            raise RuntimeError(f"Load test simulated error {i + 1}/5 — service unavailable")
        except RuntimeError:
            logger.exception(
                f"Load test ERROR {i + 1}/5",
                extra={"custom_dimensions": {"endpoint": "/load", "error_iteration": i + 1}},
            )

    return jsonify({
        "message": "load burst generated",
        "info_logs": 5,
        "error_logs": errors_generated,
        "note": "Check AppExceptions and AppTraces in Log Analytics",
    })


@app.route("/status")
def status():
    return jsonify({
        "service": "demoapp",
        "counters": _counters,
        "appinsights_connected": bool(connection_string),
        "endpoints": ["/health", "/orders", "/crash", "/slow", "/load", "/status"],
    })


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

if __name__ == "__main__":
    port = int(os.environ.get("PORT", 5000))
    logger.info(f"Starting demoapp on port {port}")
    app.run(host="0.0.0.0", port=port, debug=False)
