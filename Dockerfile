ARG PYTHON_VERSION=3.13

FROM python:${PYTHON_VERSION}-slim-bookworm AS python-runtime

FROM debian:sid-slim
LABEL org.opencontainers.image.source="https://github.com/stephanlensky/zendriver-docker"

ARG USER=chrome-user
ARG PUID=1000
ARG PGID=1000
ARG RENDER_GROUP_GID=107

ENV DOCKER_USER=$USER
ENV PUID=$PUID
ENV PGID=$PGID

USER root
RUN groupadd -g $PGID $USER && \
    groupadd -g $RENDER_GROUP_GID docker-render && \
    useradd -ms /bin/bash -u $PUID -g $PGID $USER && \
    usermod -aG docker-render $USER

RUN apt-get update && \
    DEBIAN_FRONTEND=noninteractive \
    apt-get install -y --no-install-recommends \
        ca-certificates \
        chromium \
        curl \
        openssh-client \
        openssl \
        sway \
        wayvnc && \
    ln -sf /usr/bin/chromium /usr/local/bin/google-chrome-stable && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*

COPY --from=python-runtime /usr/local /usr/local
RUN mkdir -p \
        /home/$DOCKER_USER/.config/sway \
        /home/$DOCKER_USER/.config/wayvnc
COPY docker/sway/config /home/$DOCKER_USER/.config/sway/config
COPY docker/wayvnc/config /home/$DOCKER_USER/.config/wayvnc/config
COPY docker/entrypoint.sh /
COPY docker/entrypoint_user.sh /
RUN mkdir /certs && \
    chmod +x /entrypoint.sh /entrypoint_user.sh && \
    chown -R $DOCKER_USER:$DOCKER_USER \
        /certs \
        /entrypoint.sh \
        /entrypoint_user.sh \
        /home/$DOCKER_USER/.config

ARG ENABLE_XWAYLAND

# install xwayland
RUN if [ "$ENABLE_XWAYLAND" = "true" ]; then \
    apt-get update && \
    apt-get -y install xwayland && \
    Xwayland -version && \
    echo "Xwayland installed."; \
    else \
    echo "Xwayland installation skipped."; \
    fi

# set DISPLAY for xwayland
RUN if [ "$ENABLE_XWAYLAND" = "true" ]; then \
    sed -i '/^export XDG_RUNTIME_DIR/i \
    export DISPLAY=${DISPLAY:-:0}' \
    /entrypoint_user.sh; \
    fi

# add `xwayland enable` to sway config
RUN if [ "$ENABLE_XWAYLAND" = "true" ]; then \
    sed -i 's/xwayland disable/xwayland enable/' \
    /home/$DOCKER_USER/.config/sway/config; \
    fi

ARG SWAY_UNSUPPORTED_GPU

# add `--unsupported-gpu` flag to sway command
RUN if [ "$SWAY_UNSUPPORTED_GPU" = "true" ]; then \
    sed -i 's/sway &/sway --unsupported-gpu \&/' /entrypoint_user.sh; \
    fi

ENV PYTHONUNBUFFERED=1

COPY --from=ghcr.io/astral-sh/uv:latest /uv /uvx /bin/

ENV UV_COMPILE_BYTECODE=1
ENV UV_LINK_MODE=copy

# Make directory for the app
RUN mkdir /app
RUN chown $DOCKER_USER:$DOCKER_USER /app

# Switch to the non-root user
USER $DOCKER_USER

# Set the working directory
WORKDIR /app

# Install the Python project's dependencies using the lockfile and settings
COPY --chown=$DOCKER_USER:$DOCKER_USER pyproject.toml uv.lock /app/
RUN --mount=type=cache,target=/home/$DOCKER_USER/.cache/uv,uid=$PUID,gid=$PGID \
    uv sync --frozen --python /usr/local/bin/python3 --no-install-project

# Then, add the rest of the project source code and install it
# Installing separately from its dependencies allows optimal layer caching
COPY --chown=$DOCKER_USER:$DOCKER_USER . /app

# Add binaries from the project's virtual environment to the PATH
ENV PATH="/app/.venv/bin:/usr/local/bin:$PATH"

# Sync the project's dependencies and install the project
RUN --mount=type=cache,target=/home/$DOCKER_USER/.cache/uv,uid=$PUID,gid=$PGID \
    uv sync --frozen --python /usr/local/bin/python3

USER root

# Pass custom command to entrypoint script provided by the base image
ENTRYPOINT ["/entrypoint.sh"]
CMD [".venv/bin/python", "-m" ,"app.main"]
