
#!/usr/bin/env bash

set -Eeuo pipefail

LOG_FILE="$RUNNER_TEMP/node-red.log"
PID_FILE="$RUNNER_TEMP/node-red.pid"
HOME_FILE="$RUNNER_TEMP/home.html"
HEALTH_FILE="$RUNNER_TEMP/health.json"
CURL_ERROR="$RUNNER_TEMP/curl-error.log"

# --------------------------------
# PROCESS VALIDATION
# --------------------------------

if [ ! -f "$PID_FILE" ]; then
    echo "ERROR: Node-RED PID file not found."
    exit 1
fi

NODE_RED_PID=$(cat "$PID_FILE")

# --------------------------------
# HOMEPAGE HTTP CHECK
# --------------------------------

echo ""
echo "======================================"
echo "       HOMEPAGE HTTP CHECK"
echo "======================================"

HOMEPAGE_READY=false

for attempt in {1..30}; do

    if ! kill -0 "$NODE_RED_PID" 2>/dev/null; then
        echo "ERROR: Node-RED process stopped."
        cat "$LOG_FILE"
        exit 1
    fi

    if HTTP_STATUS=$(curl -sS \
        -o "$HOME_FILE" \
        -w "%{http_code}" \
        http://127.0.0.1:1880/ \
        2>"$CURL_ERROR") && [ "$HTTP_STATUS" = "200" ]; then

        HOMEPAGE_READY=true
        echo "Homepage HTTP status: $HTTP_STATUS"
        echo "Homepage is responding."
        break
    fi

    echo "Attempt $attempt/30: Homepage not ready."
    sleep 1

done

if [ "$HOMEPAGE_READY" != "true" ]; then
    echo "ERROR: Homepage did not return HTTP 200."
    cat "$CURL_ERROR"
    exit 1
fi

# --------------------------------
# HEALTH ENDPOINT HTTP CHECK
# --------------------------------

echo ""
echo "======================================"
echo "       HEALTH ENDPOINT CHECK"
echo "======================================"

HEALTHY=false

for attempt in {1..30}; do

    if ! kill -0 "$NODE_RED_PID" 2>/dev/null; then
        echo "ERROR: Node-RED process stopped."
        cat "$LOG_FILE"
        exit 1
    fi

    if HTTP_STATUS=$(curl -sS \
        -o "$HEALTH_FILE" \
        -w "%{http_code}" \
        http://127.0.0.1:1880/health \
        2>"$CURL_ERROR") && [ "$HTTP_STATUS" = "200" ]; then

        echo "Health endpoint HTTP status: $HTTP_STATUS"

        if node -e '
            const fs = require("fs");

            const health = JSON.parse(
                fs.readFileSync(process.argv[1], "utf8")
            );

            console.log("Application status:", health.status);

            if (health.status !== "running") {
                console.error("Health validation failed.");
                process.exit(1);
            }

            console.log("Health validation passed.");
        ' "$HEALTH_FILE"; then

            HEALTHY=true
            break

        else
            echo "ERROR: Health response validation failed."
            exit 1
        fi
    fi

    echo "Attempt $attempt/30: Health endpoint not ready."
    sleep 1

done

if [ "$HEALTHY" != "true" ]; then
    echo "ERROR: Health endpoint did not become healthy."
    cat "$CURL_ERROR"
    exit 1
fi

# --------------------------------
# FINAL RESULT
# --------------------------------

echo ""
echo "======================================"
echo "     ALL ENDPOINT CHECKS PASSED"
echo "======================================"
