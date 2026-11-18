#!/usr/bin/env bash
# Update the Claude server on the host. Run it in the clone of the project.
#   update.sh              pull the current branch, build the image from the committed code, run the container
#   update.sh --dry-run    print the steps; run no git command and no Docker command that changes something
# The script works on the repository that it is in. It does not switch the branch. It does not pull the
# dependencies. It never prints a secret. It stops at the first error with a non-zero exit code.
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

    # The variables of compose.yaml.
    export CLAUDE_SERVER_VAULT="$vault_dir" HOST_UID HOST_GID
    HOST_UID="$(id -u)"
    HOST_GID="$(id -g)"
    printf 'update: compose variable CLAUDE_SERVER_VAULT=%s\n' "$CLAUDE_SERVER_VAULT"
    # The host folder of the workspaces: CLAUDE_SERVER_WORKSPACES in .env, else the folder claude-code next to
    # the folder of the workspace repository. A relative path is relative to the project folder.
    local workspaces=""
    if [[ -f "$project/.env" ]]; then
        workspaces="$(sed -n 's/^CLAUDE_SERVER_WORKSPACES=//p' "$project/.env" | tail -n 1)"
    fi
    workspaces="${workspaces:-../../../../claude-code}"
    [[ "$workspaces" == /* ]] || workspaces="$project/$workspaces"
    export CLAUDE_SERVER_WORKSPACES="$workspaces"
    printf 'update: compose variable CLAUDE_SERVER_WORKSPACES=%s\n' "$CLAUDE_SERVER_WORKSPACES"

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
    act mkdir -p "$project/.local_assets/home" "$CLAUDE_SERVER_WORKSPACES"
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

# The body is in a function, so that bash has read the whole script before the pull changes the file.
main "$@"
exit
