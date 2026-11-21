# Image of the Claude server.
# The build context is .local_assets/build/ of the project. update.sh fills it with git archive of this project
# into opt/gustaw/claude_server/, and the schema file of the Agent Broker into opt/gustaw/gustaw_agent_broker/.
# A host with a vault mounts the vault and the vault tool beside the code (compose.override.yaml of the host).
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

# Python, and the tools of Claude Code: its Bash tool runs in this container.
RUN apt-get update \
    && apt-get install -y --no-install-recommends python3 python3-venv python3-pip ca-certificates git \
        nodejs npm build-essential curl ripgrep jq ${EXTRA_APT_PACKAGES} \
    && rm -rf /var/lib/apt/lists/*

# The pinned packages first: Docker reuses this layer while requirements.txt does not change.
COPY opt/gustaw/claude_server/requirements.txt /tmp/requirements.txt
RUN python3 -m venv /opt/venv \
    && grep -v '^-e ' /tmp/requirements.txt > /tmp/pins.txt \
    && pip install -r /tmp/pins.txt

COPY opt /opt
WORKDIR /opt/gustaw/claude_server
RUN pip install -r requirements.txt -r requirements-dev.txt

ENV CLAUDE_SERVER_COMMIT=${CLAUDE_SERVER_COMMIT}
ENV CLAUDE_SERVER_COMMIT_DATE="${CLAUDE_SERVER_COMMIT_DATE}" \
    CLAUDE_SERVER_COMMIT_SUBJECT="${CLAUDE_SERVER_COMMIT_SUBJECT}"
ENTRYPOINT ["python", "-m", "claude_code_server"]
