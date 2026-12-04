# Image of the Claude server.
# The build context is .local_assets/build/ of the project. update.sh fills it with git archive of this project
# into opt/gustaw_claude_server/, and the schema file of the Agent Broker into opt/gustaw_agent_broker/.
# A host mounts the socket folder of vaultkeeper, or the vault and the vault tool beside the code (compose.override.yaml).
# The digest pins the base image, and APT_SNAPSHOT pins the apt packages to a snapshot of the Ubuntu archive.
# Fixes of OS packages: set APT_SNAPSHOT to a newer time in UTC. A new base image: set its digest in BASE_IMAGE.
# Commit, then deploy. The label gustaw.base.image records BASE_IMAGE in the image.
ARG BASE_IMAGE=ubuntu:26.04@sha256:d66b366dac61b575bee2aef07e9c26e8070096fbe84a3d4d3eb0da069b5d76db
FROM ${BASE_IMAGE}
ARG BASE_IMAGE
LABEL gustaw.base.image=${BASE_IMAGE}

ARG APT_SNAPSHOT=20261128T000000Z

ARG EXTRA_APT_PACKAGES=""
ENV DEBIAN_FRONTEND=noninteractive \
    PYTHONUNBUFFERED=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PIP_NO_CACHE_DIR=1 \
    PATH=/opt/venv/bin:$PATH

# Python, and the tools of Claude Code: its Bash tool runs in this container.
# ca-certificates from the live archive first: apt needs it for the HTTPS snapshot. Then the snapshot is an apt setting:
# with the option --snapshot on one command only, apt installs from the live archive. A failed snapshot stops the build.
# /usr/bin/pebble of the base image is not used: the removal removes its findings.
# The snapshot server can fail to deliver an index file: apt retries each download.
RUN printf 'Acquire::Retries "10";\nAcquire::http::Timeout "120";\nAcquire::https::Timeout "120";\n' > /etc/apt/apt.conf.d/80-retries \
    && apt-get update -q \
    && apt-get install -y -q --no-install-recommends ca-certificates \
    && printf 'APT::Snapshot "%s";\n' "$APT_SNAPSHOT" > /etc/apt/apt.conf.d/90-snapshot \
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
