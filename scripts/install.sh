#!/bin/bash
set -euo pipefail

APP_NAME="${1:-}"
SPECIFIC_FILE="${2:-}"

if [ -z "${APP_NAME}" ]; then
    echo "❌ Usage: curl -sSL https://yellowbox.itblognote.com/scripts/install.sh | bash -s -- <app_name> [specific_file]" >&2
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

# Choose system-wide or user-local install path
if [ "$(id -u)" -eq 0 ]; then
    INSTALL_DIR="/usr/local/bin"
    echo "🛡️ Root privileges detected. Installing system-wide to ${INSTALL_DIR}..."
else
    INSTALL_DIR="${HOME}/.local/bin"
    echo "👤 Normal user detected. Installing locally to ${INSTALL_DIR}..."
    mkdir -p "${INSTALL_DIR}"
fi

echo "📦 Installing ${APP_NAME}..."
while IFS= read -r FILE; do
    [ -z "${FILE}" ] && continue
    echo "⏬ Fetching ${FILE}..."
    URL="${BASE_URL}/${APP_NAME}/${TARGET}/${FILE}"
    TMP_FILE="${INSTALL_DIR}/${FILE}.tmp"

    if ! curl -fsSL "${URL}" -o "${TMP_FILE}"; then
        rm -f "${TMP_FILE}"
        echo "❌ Failed to download ${URL}" >&2
        exit 1
    fi
    chmod +x "${TMP_FILE}"
    mv -f "${TMP_FILE}" "${INSTALL_DIR}/${FILE}"
done <<< "${FILES}"

echo "✅ Done!"

# Ensure user-local bin directory is configured in shell RC if missing from PATH
if [ "$(id -u)" -ne 0 ]; then
    if [[ ":${PATH}:" != *":${INSTALL_DIR}:"* ]]; then
        SHELL_NAME="$(basename "${SHELL:-}")"
        case "${SHELL_NAME}" in
            zsh)
                SHELL_RC="${HOME}/.zshrc"
                ;;
            bash)
                if [ "${OS}" = "darwin" ] && { [ -f "${HOME}/.bash_profile" ] || [ ! -f "${HOME}/.bashrc" ]; }; then
                    SHELL_RC="${HOME}/.bash_profile"
                else
                    SHELL_RC="${HOME}/.bashrc"
                fi
                ;;
            *)
                SHELL_RC="${HOME}/.profile"
                ;;
        esac

        PATH_LINE='export PATH="$HOME/.local/bin:$PATH"'
        echo ""
        if [ -f "${SHELL_RC}" ] && grep -Fq '.local/bin' "${SHELL_RC}"; then
            echo "ℹ️  ${INSTALL_DIR} is already configured in ${SHELL_RC}."
        else
            printf '\n# Added by YellowBox\n%s\n' "${PATH_LINE}" >> "${SHELL_RC}"
            echo "🔧 Added ${INSTALL_DIR} to ${SHELL_RC}."
        fi
        echo "   Run 'source ${SHELL_RC}' or restart your terminal to use ${APP_NAME} from anywhere."
    fi
fi
