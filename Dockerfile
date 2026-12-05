# Image of the Claude server.
# The build context is .local_assets/build/ of the project. update.sh fills it with git archive of this project
# into opt/gustaw_claude_server/, and the schema file of the Agent Broker into opt/gustaw_agent_broker/.
# A host mounts the socket folder of vaultkeeper, or the vault and the vault tool beside the code (compose.override.yaml).
# The base image floats: ARG BASE_IMAGE names it by tag. The build script pulls the tag and gives
# BASE_IMAGE with the digest of the pulled image, so the label gustaw.base.image records the digest.
# Each build upgrades the apt packages from the live Ubuntu archive. For fixes of OS packages, deploy again.
ARG BASE_IMAGE=ubuntu:26.04
FROM ${BASE_IMAGE}
ARG BASE_IMAGE
LABEL gustaw.base.image=${BASE_IMAGE}
# The build script sets BUILD_TIME at each build: each later step runs again, and apt upgrades the packages.
ARG BUILD_TIME=unknown
LABEL gustaw.build.time=${BUILD_TIME}

ARG EXTRA_APT_PACKAGES=""
ENV DEBIAN_FRONTEND=noninteractive \
    PYTHONUNBUFFERED=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PIP_NO_CACHE_DIR=1 \
    PATH=/opt/venv/bin:$PATH

# Python, and the tools of Claude Code: its Bash tool runs in this container.
# /usr/bin/pebble of the base image is not used: the removal removes its findings.
# The archive server can fail to deliver a file: apt retries each download.
RUN printf 'Acquire::Retries "10";\nAcquire::http::Timeout "120";\nAcquire::https::Timeout "120";\n' > /etc/apt/apt.conf.d/80-retries \
    && apt-get update -q --error-on=any \
    && apt-get upgrade -y -q \
    && apt-get install -y --no-install-recommends python3 python3-venv python3-pip ca-certificates git \
        nodejs npm build-essential curl ripgrep jq ${EXTRA_APT_PACKAGES} \
    && rm -f /usr/bin/pebble \
    && rm -rf /var/lib/apt/lists/*

# The pinned packages first: Docker reuses this layer while requirements.txt does not change.
COPY opt/gustaw_claude_server/requirements.txt /tmp/requirements.txt
RUN python3 -m venv /opt/venv \
    && grep -v '^-e ' /tmp/requirements.txt > /tmp/pins.txt \
    && pip install -r /tmp/pins.txt

COPY opt /opt
WORKDIR /opt/gustaw_claude_server
RUN pip install -r requirements.txt -r requirements-dev.txt

# Declared here, not at the top: each RUN after an ARG depends on its value, and a new commit would rebuild each layer.
ARG GUSTAW_CLAUDE_SERVER_COMMIT=unknown
ARG GUSTAW_CLAUDE_SERVER_COMMIT_DATE=
ARG GUSTAW_CLAUDE_SERVER_COMMIT_SUBJECT=
ENV GUSTAW_CLAUDE_SERVER_COMMIT=${GUSTAW_CLAUDE_SERVER_COMMIT}
ENV GUSTAW_CLAUDE_SERVER_COMMIT_DATE="${GUSTAW_CLAUDE_SERVER_COMMIT_DATE}" \
    GUSTAW_CLAUDE_SERVER_COMMIT_SUBJECT="${GUSTAW_CLAUDE_SERVER_COMMIT_SUBJECT}"
ENTRYPOINT ["python", "-m", "gustaw_claude_server"]
