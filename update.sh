#!/usr/bin/env bash
# Update the Claude server on the host. Run it in the clone of the project.
#   update.sh              pull the current branch, build the image from the committed code, run the container
#   update.sh --dry-run    print the steps; run no git command and no Docker command that changes something
# The script works on the repository that it is in. It does not switch the branch. It does not pull the
# dependencies. It never prints a secret. It stops at the first error with a non-zero exit code.
# The container runs as the user of this script. Its folders are the XDG folders of that user, below gustaw/claude_server.
# The script writes the variables of compose.yaml into .env. The operator values are in config.env of the
# configuration folder, one KEY=VALUE in each line:
#   CLAUDE_SERVER_WORKSPACES   the absolute host folder of the workspaces (default: workspaces/ of the data folder)
#   EXTRA_APT_PACKAGES         more Ubuntu packages for the image
# A variable of the environment replaces the value of config.env.
set -euo pipefail

# The names of the dependencies in dependencies.txt that this script needs.
MAYA="maya-agent-kit"
VAULT="vault-claude_server"
BROKER="gustaw_agent_broker"
# The schema file of the Agent Broker in its clone. The image holds only this file of the broker.
SCHEMA="components/client/src/agent_broker_client/messages.schema.json"

main() {
    local dry=0 project lookup step=0
    case "${1:-}" in
        "") ;;
        --dry-run) dry=1 ;;
        *) echo "usage: update.sh [--dry-run]" >&2; return 2 ;;
    esac
    project="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    lookup="$project/src/claude_code_server/dependencies.py"

    note() { step=$((step + 1)); printf 'update: step %d: %s\n' "$step" "$*"; }
    fail() { printf 'update: error: %s\n' "$*" >&2; exit 1; }
    # Run a command that changes something. In a dry run, print it.
    act() {
        if [[ $dry -eq 1 ]]; then printf 'update: would run: %s\n' "$*"; else "$@"; fi
    }
    git_() { git -C "$project" "$@"; }

    # 1. The branch and the work tree.
    note "check the clone $project"
    local branch
    branch="$(git_ symbolic-ref --quiet --short HEAD)" || fail "HEAD is detached. Check out a branch, then run the script again."
    if [[ -n "$(git_ status --porcelain --untracked-files=no)" ]]; then
        fail "the clone has local changes. Commit or discard them, then run the script again."
    fi
    printf 'update: branch %s\n' "$branch"

    # 2. Pull the current branch. The branch does not change.
    note "pull the branch $branch"
    act git -C "$project" pull --ff-only

    # 3. The dependencies: submodules or separate clones, found with the lookup of dependencies.txt.
    note "check the dependencies"
    local name folder out maya_dir="" vault_dir="" broker_dir=""
    [[ -f "$project/dependencies.txt" ]] || fail "$project/dependencies.txt is missing"
    for name in "$MAYA" "$VAULT" "$BROKER"; do
        if ! out="$(python3 "$lookup" "$name" "$project" 2>&1)"; then
            printf 'update: error: the dependency %s is missing. Run setup.sh, or clone it next to the project.\n' "$name" >&2
            printf '%s\n' "$out" >&2
            exit 1
        fi
        folder="$out"
        printf 'update: dependency %s: %s\n' "$name" "$folder"
        case "$name" in
            "$MAYA") maya_dir="$folder" ;;
            "$VAULT") vault_dir="$folder" ;;
            "$BROKER") broker_dir="$folder" ;;
        esac
    done

    # The variables of compose.yaml. The user of this script is the user of the container.
    [[ "$(id -u)" != "0" ]] || fail "do not run this script as root"
    local home="${HOME:?HOME is not set}" service="gustaw/claude_server"
    local config_dir="${XDG_CONFIG_HOME:-$home/.config}/$service"
    local data_dir="${XDG_DATA_HOME:-$home/.local/share}/$service"
    local state_dir="${XDG_STATE_HOME:-$home/.local/state}/$service"
    local config_env="$config_dir/config.env"
    export CLAUDE_SERVER_VAULT="$vault_dir" HOST_UID HOST_GID CLAUDE_SERVER_CONFIG_DIR="$config_dir" \
        CLAUDE_SERVER_HOME_DIR="$data_dir/home" CLAUDE_SERVER_LOG_DIR="$state_dir/logs" \
        CLAUDE_SERVER_WORKSPACES EXTRA_APT_PACKAGES
    HOST_UID="$(id -u)"
    HOST_GID="$(id -g)"
    CLAUDE_SERVER_WORKSPACES="${CLAUDE_SERVER_WORKSPACES:-$(config_value CLAUDE_SERVER_WORKSPACES "$config_env")}"
    CLAUDE_SERVER_WORKSPACES="${CLAUDE_SERVER_WORKSPACES:-$data_dir/workspaces}"
    [[ "$CLAUDE_SERVER_WORKSPACES" == /* ]] || fail "CLAUDE_SERVER_WORKSPACES must be an absolute path"
    EXTRA_APT_PACKAGES="${EXTRA_APT_PACKAGES:-$(config_value EXTRA_APT_PACKAGES "$config_env")}"
    local var vars="HOST_UID HOST_GID CLAUDE_SERVER_VAULT CLAUDE_SERVER_CONFIG_DIR CLAUDE_SERVER_HOME_DIR CLAUDE_SERVER_LOG_DIR CLAUDE_SERVER_WORKSPACES EXTRA_APT_PACKAGES"
    for var in $vars; do
        printf 'update: compose variable %s=%s\n' "$var" "${!var}"
    done

    # 4. Build the image from the committed code, not from the work tree.
    note "build the image from the commit $(git_ rev-parse --short=12 HEAD)"
    local context="$project/.local_assets/build" layout="workspace/projects/gustaw"
    act rm -rf "$context"
    act mkdir -p "$context/$layout/gustaw_claude_server" "$context/$layout/gustaw_agent_broker" "$context/workspace/maya"
    if [[ $dry -eq 1 ]]; then
        printf 'update: would run: git archive HEAD of the project into %s\n' "$context/$layout/gustaw_claude_server"
        printf 'update: would run: git archive HEAD tools/auth of %s into %s\n' "$maya_dir" "$context/workspace/maya"
        printf 'update: would run: git archive HEAD %s of %s into %s\n' "$SCHEMA" "$broker_dir" "$context/$layout/gustaw_agent_broker"
    else
        git_ archive HEAD | tar -x -C "$context/$layout/gustaw_claude_server"
        git -C "$maya_dir" archive HEAD tools/auth | tar -x -C "$context/workspace/maya"
        git -C "$broker_dir" archive HEAD "$SCHEMA" | tar -x -C "$context/$layout/gustaw_agent_broker"
        # One fixed time for all files: Docker then reuses the layers of files that did not change.
        find "$context" -exec touch -h -d @0 {} +
    fi
    # The folders of the mounts of compose.yaml. Make them here: Docker would make them as root.
    act mkdir -p "$CLAUDE_SERVER_CONFIG_DIR" "$CLAUDE_SERVER_HOME_DIR" "$CLAUDE_SERVER_LOG_DIR" "$CLAUDE_SERVER_WORKSPACES"
    # Plain docker compose commands in the project folder read the same values from .env.
    if [[ $dry -eq 1 ]]; then
        printf 'update: would write %s\n' "$project/.env"
    else
        {
            echo "# Written by update.sh. Do not edit: run update.sh again."
            for var in $vars; do
                printf '%s=%s\n' "$var" "${!var}"
            done
        } > "$project/.env"
    fi
    export CLAUDE_SERVER_COMMIT CLAUDE_SERVER_COMMIT_DATE CLAUDE_SERVER_COMMIT_SUBJECT
    CLAUDE_SERVER_COMMIT="$(git_ rev-parse --short=12 HEAD)"
    CLAUDE_SERVER_COMMIT_DATE="$(git_ log -1 --format=%cI)"
    CLAUDE_SERVER_COMMIT_SUBJECT="$(git_ log -1 --format=%s)"
    act docker compose --project-directory "$project" -f "$project/compose.yaml" build

    # 5. Create the container again from the new image.
    note "run the container"
    act docker compose --project-directory "$project" -f "$project/compose.yaml" up -d
    note "done"
}

# The value of KEY in a file of KEY=VALUE lines. Empty if the file or the key does not exist.
config_value() {
    [[ -f "$2" ]] || return 0
    sed -n "s/^$1=//p" "$2" | tail -n 1
}

# The body is in a function, so that bash has read the whole script before the pull changes the file.
main "$@"
exit
