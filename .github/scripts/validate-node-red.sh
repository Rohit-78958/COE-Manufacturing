
#!/usr/bin/env bash

set -Eeuo pipefail

: "${NODE_RED_DIR:?NODE_RED_DIR is not set}"
: "${NODE_RED_USER_DIR:?NODE_RED_USER_DIR is not set}"

LOG_FILE="$RUNNER_TEMP/node-red.log"
PID_FILE="$RUNNER_TEMP/node-red.pid"
HOME_FILE="$RUNNER_TEMP/home.html"
HEALTH_FILE="$RUNNER_TEMP/health.json"
CURL_ERROR="$RUNNER_TEMP/curl-error.log"

# --------------------------------
# INSTALLATION VALIDATION
# --------------------------------

echo "======================================"
echo "       INSTALLATION VALIDATION"
echo "======================================"

if [ ! -f "$NODE_RED_DIR/node_modules/node-red/red.js" ]; then
    echo "ERROR: Node-RED runtime not found."
    exit 1
fi

if [ ! -d "$NODE_RED_USER_DIR/node_modules/node-red-contrib-s7" ]; then
    echo "ERROR: S7 dependency not found."
    exit 1
fi

echo "Node-RED runtime found."
echo "S7 dependency found."

# --------------------------------
# PROCESS VALIDATION
# --------------------------------

if [ ! -f "$PID_FILE" ]; then
    echo "ERROR: Node-RED PID file not found."
    exit 1
fi

NODE_RED_PID=$(cat "$PID_FILE")

# --------------------------------
# FLOW LOADING VALIDATION
# --------------------------------

echo ""
echo "======================================"
echo "       FLOW LOADING VALIDATION"
echo "======================================"

FLOWS_STARTED=false

for attempt in {1..30}; do

    if ! kill -0 "$NODE_RED_PID" 2>/dev/null; then
        echo "ERROR: Node-RED stopped during startup."
        cat "$LOG_FILE"
        exit 1
    fi

    if grep -Fq "Waiting for missing types to be registered" "$LOG_FILE"; then
        echo "ERROR: Missing Node-RED node types detected."
        cat "$LOG_FILE"
        exit 1
    fi

    if grep -Fq "Started flows" "$LOG_FILE"; then
        FLOWS_STARTED=true
        echo "SUCCESS: Node-RED reports Started flows."
        break
    fi

    echo "Attempt $attempt/30: Waiting for flows to start..."
    sleep 1
done

if [ "$FLOWS_STARTED" != "true" ]; then
    echo "ERROR: Node-RED did not confirm flow startup."
    cat "$LOG_FILE"
    exit 1
fi

echo "Flow loading validation passed."

# --------------------------------
# HOMEPAGE AVAILABILITY CHECK
# --------------------------------

echo ""
echo "======================================"
echo "       HOMEPAGE AVAILABILITY"
echo "======================================"

HOMEPAGE_READY=false

for attempt in {1..30}; do

    if ! kill -0 "$NODE_RED_PID" 2>/dev/null; then
        echo "ERROR: Node-RED process stopped."
        cat "$LOG_FILE"
        exit 1
    fi

    if curl -fsS \
        http://127.0.0.1:1880/ \
        -o "$HOME_FILE" \
        2>"$CURL_ERROR"; then

        HOMEPAGE_READY=true
        echo "Homepage is responding."
        break
    fi

    echo "Attempt $attempt/30: Homepage not ready."
    sleep 1
done

if [ "$HOMEPAGE_READY" != "true" ]; then
    echo "ERROR: Node-RED homepage is unreachable."
    cat "$CURL_ERROR"
    cat "$LOG_FILE"
    exit 1
fi

# --------------------------------
# HEALTH ENDPOINT CHECK
# --------------------------------

echo ""
echo "======================================"
echo "          HEALTH CHECK"
echo "======================================"

HEALTHY=false

for attempt in {1..30}; do

    if ! kill -0 "$NODE_RED_PID" 2>/dev/null; then
        echo "ERROR: Node-RED process stopped."
        cat "$LOG_FILE"
        exit 1
    fi

    if curl -fsS \
        http://127.0.0.1:1880/health \
        -o "$HEALTH_FILE" \
        2>"$CURL_ERROR"; then

        echo "Health endpoint responded."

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
    echo "ERROR: Node-RED failed to become healthy."
    cat "$CURL_ERROR"
    cat "$LOG_FILE"
    exit 1
fi

# --------------------------------
# FINAL RESULT
# --------------------------------

echo ""
echo "======================================"
echo "        ALL CI CHECKS PASSED"
echo "======================================"

