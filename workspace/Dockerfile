FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    openssh-server sudo curl git ca-certificates \
    && mkdir -p /run/sshd \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

RUN curl -fsSL https://deb.nodesource.com/setup_22.x | bash - \
    && apt-get update \
    && apt-get install -y nodejs \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

RUN groupadd --gid 1001 agent \
    && useradd --uid 1001 --gid 1001 -m -s /bin/bash agent \
    && mkdir -p /home/agent/.ssh /home/agent/.claude \
    && chown -R agent:agent /home/agent \
    && usermod -aG sudo agent

RUN printf '%s\n' \
    'PubkeyAuthentication yes' \
    'PasswordAuthentication no' \
    'PermitRootLogin no' \
    'AllowUsers agent' \
    >> /etc/ssh/sshd_config

ARG CLAUDE_CODE_VERSION=2.1.332
ENV PATH="/home/agent/.local/bin:${PATH}"

USER agent
RUN curl -fsSL https://claude.ai/install.sh | bash -s "${CLAUDE_CODE_VERSION}"
USER root

COPY entrypoint.sh /usr/local/bin/workspace-entrypoint

RUN chmod +x /usr/local/bin/workspace-entrypoint

EXPOSE 22

ENTRYPOINT ["/usr/local/bin/workspace-entrypoint"]
