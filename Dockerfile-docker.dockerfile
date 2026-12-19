# This Dockerfile is used to build a container image for running Ghost, a popular open-source blogging platform, on Docker.
# The image is built with official Node 26 on Debian Trixie (LTS) image and uses Google's Distroless nodejs26-debian13 image in the runtime for security and minimalism.
#
# Ghost is installed directly from the official GitHub release tarball, following the upstream `6-next` methodology:
#   * the exact release artifact and its SHA-256 are pinned, so a rebuild cannot pick up a different tarball
#     than the one that was reviewed,
#   * dependencies come from Ghost's own pruned lockfile (--frozen-lockfile), so the tree is installed
#     exactly rather than re-solved per build,
#   * Ghost's own pruner drops development TypeScript, sourcemaps, READMEs and vendored C/C++.
#
# The runtime keeps the Docker Official image layout and path (/var/lib/ghost), jemalloc and the health check,
# while keeping the non-root UID 65532 and credentials out of image layers so it can also run outside Kubernetes.
#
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

ENV NODE_ENV=production

# Define the Ghost version and the release artifact to install.
# The tarball URL and its SHA-256 are pinned together: the checksum is verified during the build below, so a
# build cannot silently install a different artifact than the one that was reviewed.
# These assets exist for Ghost 6.60.0 and later. When bumping the version, update all three values together
# (the digest is published on the GitHub release as "digest": "sha256:...").
ARG GHOST_VERSION
ENV GHOST_VERSION=$GHOST_VERSION
ENV GHOST_TARBALL_URL="https://github.com/TryGhost/Ghost/releases/download/v$GHOST_VERSION/ghost-$GHOST_VERSION.tgz"
ARG GHOST_TARBALL_SHA256
ENV GHOST_TARBALL_SHA256=$GHOST_TARBALL_SHA256

# Set the installation directory, content directory, and original content directory for Ghost
ENV GHOST_INSTALL=/var/lib/ghost
ENV GHOST_CONTENT=/var/lib/ghost/content
ENV GHOST_CONTENT_ORIGINAL=/var/lib/ghost/content.orig

# Node 26 no longer ships Corepack, so install a pinned Corepack explicitly. Corepack then installs the exact
# pnpm that Ghost pins in its "packageManager" field, keeping the package manager version-locked by the
# tarball rather than by whatever is newest on the registry.
# This runs as root because "corepack enable" writes shims into the Node installation prefix.
ARG COREPACK_VERSION=0.37.0
RUN npm install --global "corepack@${COREPACK_VERSION}" && \
    corepack enable pnpm

USER nonroot
RUN mkdir -pv "$GHOST_INSTALL"

# Keep Corepack's and pnpm's caches out of the install directory: they are derived from these variables,
# and /tmp keeps them out of the layer that is copied into the final image.
ENV XDG_CACHE_HOME=/tmp/xdg-cache
ENV XDG_DATA_HOME=/tmp/xdg-data
# Corepack downloads pnpm during the first pnpm invocation; never wait for an interactive confirmation.
ENV COREPACK_ENABLE_DOWNLOAD_PROMPT=0
WORKDIR "$GHOST_INSTALL"

# Download the release tarball and verify it against the pinned digest before anything is unpacked.
RUN curl -fsSL -o ghost.tgz "$GHOST_TARBALL_URL"
RUN echo "$GHOST_TARBALL_SHA256 ghost.tgz" | sha256sum -c -

# The release tarball has no leading "package/" component, unlike an npm pack, so it unpacks flat into
# the install directory. There is no "versions/" directory and no "current" symlink: the entrypoint and
# the CMD below are adjusted to match this layout.
RUN tar --extract --file ghost.tgz && \
    rm -fv ghost.tgz

# The tarball ships a pruned lockfile, so the tree is installed exactly as locked, not re-solved.
RUN pnpm install --prod --frozen-lockfile

# Install-time inputs only: package.json points a number of dependencies at "file:components/*.tgz", but
# pnpm extracts them into its virtual store and nothing resolves back here afterwards.
RUN rm -rf "$GHOST_INSTALL/components"

# Ghost's own pruner, as used by its production image: drops dependency TypeScript, sourcemaps, READMEs
# and vendored C/C++ (keeping licences and prebuilt .node). The tarball already has the "archive" profile
# applied, so this is mostly node_modules.
RUN node scripts/prune.mts "$GHOST_INSTALL" --profile=image

# Keep the initial content so the entrypoint can seed an empty volume with the bundled themes.
RUN mv "$GHOST_CONTENT" "$GHOST_CONTENT_ORIGINAL"
RUN mkdir -p "$GHOST_CONTENT"
RUN chmod -v 1755 "$GHOST_CONTENT"

RUN rm -rf /tmp/xdg-cache /tmp/xdg-data
RUN npm cache clean --force

# Fail the build rather than the pod: assert that the optional native dependencies are installed and load.
RUN node -e 'require("better-sqlite3"); if (!require("@tryghost/image-transform").canTransformFiles()) throw new Error("sharp not installed");'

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

# Copy the entrypoint script to the install root.
# The tarball layout has no "current" subdirectory, so the entrypoint resolves Ghost relative to the install root.
COPY --chown=65532 entrypoint.js entrypoint.js

# Expose port 2368 for Ghost
EXPOSE 2368

HEALTHCHECK --interval=30s \
            --timeout=5s \
            --retries=10 \
            --start-period=5s \
    CMD ["/nodejs/bin/node", "-e", "fetch('http://127.0.0.1:2368',{redirect:'manual'}).then(r=>process.exit(r.status<500?0:1)).catch(()=>process.exit(1))"]

# Set the command to start Ghost with the entrypoint (See https://github.com/sredevopsorg/ghost-on-kubernetes/blob/main/entrypoint.js)
# The distroless Node image's ENTRYPOINT is already /nodejs/bin/node, so CMD must be the script path only.
CMD ["entrypoint.js"]
