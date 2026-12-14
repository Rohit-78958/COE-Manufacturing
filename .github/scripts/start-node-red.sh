
#!/usr/bin/env bash

set -Eeuo pipefail

# Read paths supplied by GitHub Actions.
: "${NODE_RED_DIR:?NODE_RED_DIR is not set}"
: "${NODE_RED_USER_DIR:?NODE_RED_USER_DIR is not set}"
: "${FLOW_FILE:?FLOW_FILE is not set}"

NODE_RED="$NODE_RED_DIR/node_modules/node-red/red.js"
LOG_FILE="$RUNNER_TEMP/node-red.log"
PID_FILE="$RUNNER_TEMP/node-red.pid"

echo "======================================"
echo "          STARTING NODE-RED"
echo "======================================"

# Verify Node-RED installation.
if [ ! -f "$NODE_RED" ]; then
    echo "ERROR: Node-RED installation not found: $NODE_RED"
    exit 1
fi

# Verify S7 dependency installation.
if [ ! -d "$NODE_RED_USER_DIR/node_modules/node-red-contrib-s7" ]; then
    echo "ERROR: S7 dependency not found."
    exit 1
fi

# Verify flow file.
if [ ! -f "$FLOW_FILE" ]; then
    echo "ERROR: Flow file not found: $FLOW_FILE"
    exit 1
fi

# Remove any previous PID file.
rm -f "$PID_FILE"

# Clear previous logs.
: > "$LOG_FILE"

# Start Node-RED in the background.
nohup node "$NODE_RED" \
    --userDir "$NODE_RED_USER_DIR" \
    --port 1880 \
    "$FLOW_FILE" \
    </dev/null > "$LOG_FILE" 2>&1 &

NODE_RED_PID=$!

# Save PID for subsequent workflow steps.
echo "$NODE_RED_PID" > "$PID_FILE"

echo "Node-RED PID: $NODE_RED_PID"
echo "Node-RED startup initiated."
