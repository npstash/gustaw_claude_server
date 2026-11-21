#!/usr/bin/env bash
# Prepare the deployment of the Claude server for the current user.
#   prepare.sh                     make the host folders, copy compose.yaml into the deploy folder, write .env beside it
#   prepare.sh --override FILE     also copy FILE as compose.override.yaml, and write the folders of the vault into .env
#   prepare.sh --dry-run ...       print the steps; change nothing
# Run it as the user that owns the service, not as root. It changes no folder or file that exists.
# The operator values are in config.env of the configuration folder, one KEY=VALUE in each line:
#   CLAUDE_SERVER_WORKSPACES   the absolute host folder of the workspaces (default: workspaces/ of the data folder)
# A variable of the environment replaces the value of config.env.
set -euo pipefail

SERVICE="claude_server"
APP_FOLDER="gustaw/claude_server"
VAULT="vault-claude_server"
MAYA="maya-agent-kit"
PROJECT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOOKUP="$PROJECT/src/claude_code_server/dependencies.py"

fail() { echo "prepare: $*" >&2; exit 1; }

dry=0 override=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run) dry=1; shift ;;
        --override) [[ $# -ge 2 ]] || fail "--override needs a file"; override="$2"; shift 2 ;;
        *) echo "usage: prepare.sh [--dry-run] [--override FILE]" >&2; exit 2 ;;
    esac
done
act() { if [[ $dry -eq 1 ]]; then echo "prepare: would run: $*"; else "$@"; fi; }
# The value of KEY in a file of KEY=VALUE lines. Empty if the file or the key does not exist.
config_value() { [[ -f "$2" ]] || return 0; sed -n "s/^$1=//p" "$2" | tail -n 1; }

[[ "$(id -u)" != "0" ]] || fail "do not run this script as root"
id -nG | tr ' ' '\n' | grep -qx docker || fail "the user $(id -un) is not in the group docker"
[[ -z "$override" || -f "$override" ]] || fail "the file $override does not exist"

HOST_UID="$(id -u)"
HOST_GID="$(id -g)"
HOST_HOME="${HOME:?HOME is not set}"
HOST_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOST_HOME/.config}"
HOST_DATA_HOME="${XDG_DATA_HOME:-$HOST_HOME/.local/share}"
HOST_STATE_HOME="${XDG_STATE_HOME:-$HOST_HOME/.local/state}"
DEPLOY_DIR="$HOST_HOME/containers/$SERVICE"
DATA_DIR="$HOST_DATA_HOME/$APP_FOLDER"
CLAUDE_SERVER_WORKSPACES="${CLAUDE_SERVER_WORKSPACES:-$(config_value CLAUDE_SERVER_WORKSPACES "$HOST_CONFIG_HOME/$APP_FOLDER/config.env")}"
CLAUDE_SERVER_WORKSPACES="${CLAUDE_SERVER_WORKSPACES:-$DATA_DIR/workspaces}"
[[ "$CLAUDE_SERVER_WORKSPACES" == /* ]] || fail "CLAUDE_SERVER_WORKSPACES must be an absolute path"
VARS="HOST_UID HOST_GID HOST_CONFIG_HOME HOST_DATA_HOME HOST_STATE_HOME CLAUDE_SERVER_WORKSPACES"

if [[ -n "$override" ]]; then
    VAULT_DIR="$(python3 "$LOOKUP" "$VAULT" "$PROJECT")" || fail "the vault $VAULT is not found"
    VAULT_TOOL_DIR="$(python3 "$LOOKUP" "$MAYA" "$PROJECT")/tools/auth" || fail "$MAYA is not found"
    VARS="$VARS VAULT_DIR VAULT_TOOL_DIR"
fi

act mkdir -p \
    "$HOST_CONFIG_HOME/$APP_FOLDER" \
    "$DATA_DIR/claude" \
    "$HOST_STATE_HOME/$APP_FOLDER" \
    "$CLAUDE_SERVER_WORKSPACES" \
    "$DEPLOY_DIR"
# The configuration file of Claude Code. A bind mount of a missing file fails.
if [[ ! -e "$DATA_DIR/claude.json" ]]; then
    if [[ $dry -eq 1 ]]; then echo "prepare: would write {} into $DATA_DIR/claude.json"; else echo '{}' > "$DATA_DIR/claude.json"; fi
fi

act cp "$PROJECT/compose.yaml" "$DEPLOY_DIR/compose.yaml"
if [[ -n "$override" ]]; then
    act cp "$override" "$DEPLOY_DIR/compose.override.yaml"
else
    act rm -f "$DEPLOY_DIR/compose.override.yaml"
fi
if [[ $dry -eq 1 ]]; then
    echo "prepare: would write $DEPLOY_DIR/.env:"
else
    {
        echo "# Written by prepare.sh. Do not edit: run prepare.sh again."
        for var in $VARS; do printf '%s=%s\n' "$var" "${!var}"; done
    } > "$DEPLOY_DIR/.env"
    echo "prepare: wrote $DEPLOY_DIR/.env:"
fi
for var in $VARS; do printf '  %s=%s\n' "$var" "${!var}"; done
