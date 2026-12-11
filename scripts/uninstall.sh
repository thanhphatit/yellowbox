#!/bin/bash
set -euo pipefail

APP_NAME="${1:-}"
SPECIFIC_FILE="${2:-}"

if [ -z "${APP_NAME}" ]; then
    echo "❌ Usage: curl -sSL https://yellowbox.itblognote.com/scripts/uninstall.sh | bash -s -- <app_name> [specific_file]" >&2
    exit 1
fi

# Detect OS and CPU architecture
OS="$(uname -s | tr '[:upper:]' '[:lower:]')"
ARCH="$(uname -m)"
TARGET=""
case "${OS}-${ARCH}" in
    darwin-arm64) TARGET="darwin-arm64" ;;
    linux-x86_64|linux-amd64) TARGET="linux-amd64" ;;
esac

if [ -z "${TARGET}" ]; then
    echo "❌ Unsupported platform: ${OS}-${ARCH}" >&2
    exit 1
fi

readonly BASE_URL="https://yellowbox.itblognote.com/bin"

if ! MANIFEST="$(curl -fsSL "${BASE_URL}/manifest.json")"; then
    echo "❌ Failed to fetch manifest from ${BASE_URL}/manifest.json" >&2
    exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
    echo "❌ python3 is required to parse the manifest." >&2
    exit 1
fi

# Parse matching tool files safely via stdin and argv
FILES="$(printf '%s' "${MANIFEST}" | python3 -c '
import json
import sys

app, target, req_file = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    data = json.load(sys.stdin)
except Exception:
    sys.exit(0)

for tool in data.get("tools", []):
    if tool.get("name") == app:
        available = tool.get("platforms", {}).get(target, [])
        if req_file:
            if req_file in available:
                print(req_file)
        else:
            for filename in available:
                print(filename)
        break
' "${APP_NAME}" "${TARGET}" "${SPECIFIC_FILE}")"

if [ -z "${FILES}" ]; then
    echo "❌ Tool '${APP_NAME}' (or file '${SPECIFIC_FILE}') not found for ${TARGET}." >&2
    exit 1
fi

echo "🧹 Uninstalling ${APP_NAME}..."
REMOVED_COUNT=0

while IFS= read -r FILE; do
    [ -z "${FILE}" ] && continue

    LOCAL_PATH="${HOME}/.local/bin/${FILE}"
    if [ -f "${LOCAL_PATH}" ]; then
        rm -f "${LOCAL_PATH}"
        echo "   🗑️  Removed: ${LOCAL_PATH}"
        REMOVED_COUNT=$((REMOVED_COUNT + 1))
    fi

    SYSTEM_PATH="/usr/local/bin/${FILE}"
    if [ -f "${SYSTEM_PATH}" ]; then
        if [ -w "/usr/local/bin" ]; then
            rm -f "${SYSTEM_PATH}"
        elif [ -r /dev/tty ]; then
            echo "   (Sudo required to remove ${SYSTEM_PATH})"
            sudo rm -f "${SYSTEM_PATH}" </dev/tty
        else
            echo "❌ Permission denied removing ${SYSTEM_PATH}. Re-run with sudo." >&2
            exit 1
        fi
        echo "   🗑️  Removed: ${SYSTEM_PATH}"
        REMOVED_COUNT=$((REMOVED_COUNT + 1))
    fi
done <<< "${FILES}"

if [ "${REMOVED_COUNT}" -eq 0 ]; then
    echo "⚠️  Could not find any installed files for '${APP_NAME}' on this system."
else
    echo "✅ ${APP_NAME} uninstalled successfully!"
fi
