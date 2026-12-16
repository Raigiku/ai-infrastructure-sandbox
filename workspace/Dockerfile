FROM ubuntu:24.04 AS base

# The clean base: Ubuntu + sshd + git/curl only. Everything else is an
# add-on script (scripts/add/*.sh) applied to the running container.
ARG AGENT_USER=agent
ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    openssh-server curl git ca-certificates \
    && mkdir -p /run/sshd \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# The agent user deliberately has no sudo access: host-side add-on scripts
# act as root via 'docker exec -u 0'; nothing inside the container needs it.
RUN groupadd --gid 1001 "${AGENT_USER}" \
    && useradd --uid 1001 --gid 1001 -m -s /bin/bash "${AGENT_USER}"

RUN printf '%s\n' \
    'PubkeyAuthentication yes' \
    'PasswordAuthentication no' \
    'PermitRootLogin no' \
    "AllowUsers ${AGENT_USER}" \
    >> /etc/ssh/sshd_config

COPY entrypoint.sh /usr/local/bin/workspace-entrypoint

RUN chmod +x /usr/local/bin/workspace-entrypoint

EXPOSE 22

ENTRYPOINT ["/usr/local/bin/workspace-entrypoint"]

FROM base AS t3-browser

COPY install-t3-browser-deps.sh /tmp/install-t3-browser-deps.sh
RUN bash /tmp/install-t3-browser-deps.sh \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /tmp/install-t3-browser-deps.sh

FROM base AS workspace
