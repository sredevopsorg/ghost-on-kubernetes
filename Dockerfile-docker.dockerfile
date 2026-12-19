# This Dockerfile is used to build a container image for running Ghost, a popular open-source blogging platform, on Docker.
# The image is built with official Node 26 on Debian Trixie (LTS)  image and uses the Google's Distroless nodejs26-debian13 image in the runtime for security and minimalism.

# Stage 1: Build Environment
FROM docker.io/node:26-trixie@sha256:649bf8f021a612ea9e7f65ca019962367d0da8a51eda87f42ea53ccd2f280a5f AS build-env
USER root
# Installs dependencies for sqlite3 node dependencies, and jemalloc for memory allocation
RUN apt update && \
    apt install -y python3-setuptools build-essential libsqlite3-dev libjemalloc2 && \
    find /usr/lib -name 'libjemalloc.so.2' -exec cp {} /libjemalloc.so.2 \; && \
    rm -rf /var/lib/apt/lists/*

# Create a new user and group named "nonroot" with the UID 65532 and GID 65532, not a member of the root, sudo, and sys groups, and set the home directory to /home/nonroot.
# This user is used to run the Ghost application in the container for security reasons.
RUN groupadd -g 65532 nonroot && \
    useradd -u 65532 -g 65532 -d /home/nonroot nonroot && \
    usermod -aG nonroot nonroot && \
    mkdir -pv /home/nonroot && \
    mkdir -pv /var/lib/ghost && \
    chown -Rfv 65532:65532 /home/nonroot && \
    chown -Rfv 65532:65532 /var/lib/ghost

# Node 26 no longer ships Corepack, so install a pinned Corepack explicitly. Corepack then provides the pnpm
# that Ghost's installation uses, with the Corepack bootstrap itself version-locked.
# This runs as root because "corepack enable" writes shims into the Node installation prefix.
ARG COREPACK_VERSION=0.37.0
ENV COREPACK_ENABLE_DOWNLOAD_PROMPT=0
ENV PNPM_HOME="/pnpm"
ENV PATH="$PNPM_HOME:$PATH"
RUN npm install --global "corepack@${COREPACK_VERSION}" && \
    corepack enable pnpm

USER nonroot
WORKDIR /home/nonroot
ENV NODE_ENV=production

# Define the GHOST_VERSION build argument and set it as an environment variable
ARG GHOST_VERSION 
ENV GHOST_VERSION=$GHOST_VERSION  

# Set the installation directory, content directory, and original content directory for Ghost
ENV GHOST_INSTALL=/var/lib/ghost
ENV GHOST_CONTENT=/var/lib/ghost/content
ENV GHOST_CONTENT_ORIGINAL=/var/lib/ghost/content.orig

RUN mkdir -pv "$GHOST_INSTALL" || true

# Install the latest version of Ghost CLI globally and config some workarounds to build arm64 version in Github without timeout failures

RUN npx ghost-cli install $GHOST_VERSION --dir $GHOST_INSTALL --db mysql --dbhost mysql --no-prompt --no-stack --no-setup --color --process local

WORKDIR /home/nonroot

# Move the original content directory to a backup location, create a new content directory, set the correct ownership and permissions, and switch back to the "node" user
RUN mv -v $GHOST_CONTENT $GHOST_CONTENT_ORIGINAL && \
    mkdir -v $GHOST_CONTENT && \
    chown -Rfv 65532 $GHOST_CONTENT_ORIGINAL && \
    chown -Rfv 65532 $GHOST_CONTENT && \
    chown -fv 65532 $GHOST_INSTALL && \
    chmod -v 1755 $GHOST_CONTENT

# Stage 2: Final Image
FROM gcr.io/distroless/nodejs26-debian13:debug-nonroot@sha256:1c7362037d3f97c9d77c4954e8a4ac527242478237e13190f36244c518ed1f57 AS runtime 

# Set the installation directory and content directory for Ghost
ENV GHOST_INSTALL_SRC=/var/lib/ghost
ENV GHOST_INSTALL=/var/lib/ghost
ENV GHOST_CONTENT=/var/lib/ghost/content
ENV GHOST_CONTENT_ORIGINAL=/var/lib/ghost/content.orig
ENV NODE_ENV=production
USER nonroot

# Copy jemalloc from build stage and use it as the default memory allocator
COPY --from=build-env /libjemalloc.so.2 /usr/lib/libjemalloc.so.2
ENV LD_PRELOAD=/usr/lib/libjemalloc.so.2

# Copy the Ghost installation directory from the build environment to the final image
COPY --from=build-env $GHOST_INSTALL_SRC $GHOST_INSTALL

# Set the working directory to the Ghost installation directory and create a volume for the content directory
# The volume is used to persist the data across container restarts, upgrades, and migrations. 
# It's going to be handled with an init container that will copy the content from your original content directory to the new content directory (If there is any)
# The CMD script will handle default themes included (Casper and Source) and init Ghost.

WORKDIR $GHOST_INSTALL
VOLUME $GHOST_CONTENT

# Copy the entrypoint script to the current Ghost version.
COPY --chown=65532 entrypoint.js current/entrypoint.js

# Expose port 2368 for Ghost
EXPOSE 2368
                 
HEALTHCHECK --interval=30s \
            --timeout=5s \
            --retries=10 \
            --start-period=5s \
    CMD ["/nodejs/bin/node", "-e", "fetch('http://127.0.0.1:2368',{redirect:'manual'}).then(r=>process.exit(r.status<500?0:1)).catch(()=>process.exit(1))"]

# Set the command to start Ghost with the entrypoint (See https://github.com/sredevopsorg/ghost-on-kubernetes/blob/main/entrypoint.js)
CMD ["current/entrypoint.js"]

                                                      
