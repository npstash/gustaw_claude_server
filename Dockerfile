# Image of the Claude server (DESIGN.md, section 9.5).
# The build context is .local_assets/build/ of the project, in the layout of the workspace.
# update.sh fills it with git archive of this project and of maya/tools/auth, and the schema file of the Agent Broker.
FROM ubuntu:26.04

ARG CLAUDE_SERVER_COMMIT=unknown
ARG CLAUDE_SERVER_COMMIT_DATE=
ARG CLAUDE_SERVER_COMMIT_SUBJECT=
ARG EXTRA_APT_PACKAGES=""
ENV DEBIAN_FRONTEND=noninteractive \
    PYTHONUNBUFFERED=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PIP_NO_CACHE_DIR=1 \
    PATH=/opt/venv/bin:$PATH

# Python, and the tools of Claude Code: its Bash tool runs in this container (DESIGN.md, section 9.3).
RUN apt-get update \
    && apt-get install -y --no-install-recommends python3 python3-venv python3-pip ca-certificates git \
        nodejs npm build-essential curl ripgrep jq ${EXTRA_APT_PACKAGES} \
    && rm -rf /var/lib/apt/lists/*

# The pinned packages first: Docker reuses this layer while requirements.txt does not change.
COPY workspace/projects/gustaw/gustaw_claude_server/requirements.txt /tmp/requirements.txt
RUN python3 -m venv /opt/venv \
    && grep -v '^-e ' /tmp/requirements.txt > /tmp/pins.txt \
    && pip install -r /tmp/pins.txt

COPY workspace /workspace
WORKDIR /workspace/projects/gustaw/gustaw_claude_server
RUN pip install -r requirements.txt -r requirements-dev.txt

ENV CLAUDE_SERVER_COMMIT=${CLAUDE_SERVER_COMMIT}
ENV CLAUDE_SERVER_COMMIT_DATE="${CLAUDE_SERVER_COMMIT_DATE}" \
    CLAUDE_SERVER_COMMIT_SUBJECT="${CLAUDE_SERVER_COMMIT_SUBJECT}"
ENTRYPOINT ["python", "-m", "claude_code_server"]
