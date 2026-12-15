FROM ubuntu:24.04

# 빌드 시 워크플로가 최신 Orca 릴리스 태그를 넣어 줍니다 (예: v1.4.239)
ARG ORCA_VERSION=latest
# Node.js 메이저 버전 (NodeSource 저장소에서 설치, apt로 보안 업데이트 반영)
ARG NODE_MAJOR=22
ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    xvfb xauth git curl ca-certificates gnupg openssh-client jq \
    build-essential python3 python3-pip python3-venv pipx \
    libgtk-3-0t64 libnss3 libasound2t64 libgbm1 libxss1 libxtst6 libnotify4 libsecret-1-0 \
 && rm -rf /var/lib/apt/lists/*

# Node.js LTS: Ubuntu 기본 nodejs(18.x, universe)는 업스트림 지원 종료라 NodeSource 사용
RUN install -d -m 0755 /etc/apt/keyrings \
 && curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key \
    | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg \
 && echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_${NODE_MAJOR}.x nodistro main" \
    > /etc/apt/sources.list.d/nodesource.list \
 && apt-get update && apt-get install -y --no-install-recommends nodejs \
 && rm -rf /var/lib/apt/lists/* \
 && node --version && npm --version

# Claude Code
RUN npm install -g @anthropic-ai/claude-code

# Ouroboros (Python 3.12 이상 필요). tui: `ouroboros tui monitor` 의존성
RUN PIPX_HOME=/opt/pipx PIPX_BIN_DIR=/usr/local/bin \
    pipx install 'ouroboros-ai[claude,tui]'

# uv/uvx: Ouroboros Claude Code 플러그인이 MCP 서버를 uvx로 띄움
RUN PIPX_HOME=/opt/pipx PIPX_BIN_DIR=/usr/local/bin pipx install uv

# Orca: 컨테이너에는 FUSE가 없으므로 AppImage를 풀어서 실행
RUN mkdir -p /opt/orca && cd /opt/orca \
 && if [ "$ORCA_VERSION" = "latest" ]; then \
      url="https://github.com/stablyai/orca/releases/latest/download/orca-linux.AppImage"; \
    else \
      url="https://github.com/stablyai/orca/releases/download/${ORCA_VERSION}/orca-linux.AppImage"; \
    fi \
 && curl -fL -o orca.AppImage "$url" \
 && chmod +x orca.AppImage \
 && ./orca.AppImage --appimage-extract >/dev/null \
 && rm orca.AppImage \
 && ln -s /opt/orca/squashfs-root/AppRun /usr/local/bin/orca-app \
 && echo "$ORCA_VERSION" > /opt/orca/VERSION

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

# TrueNAS apps 사용자(UID/GID 568)와 맞춤
RUN groupadd -g 568 orca && useradd -m -u 568 -g 568 -s /bin/bash orca
USER orca
WORKDIR /home/orca

# Claude Code는 이미지에 전역 설치되어 있어 컨테이너 안에서 자동 업데이트할 수 없음.
# 업데이트는 이미지 재빌드로 반영하므로 자동 업데이트를 끈다.
ENV DISABLE_AUTOUPDATER=1

ENV LIBGL_ALWAYS_SOFTWARE=1 \
    ORCA_PORT=6768 \
    PAIRING_ADDRESS="" \
    ORCA_EXTRA_ARGS=""

EXPOSE 6768

CMD ["/usr/local/bin/entrypoint.sh"]
