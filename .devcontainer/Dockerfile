# The bench's development image: every chain toolchain at the versions toolchains.env pins.
# Built by tools/dev-image-build, which passes each pin from toolchains.env as a build arg,
# so this file names no version of its own. Linux x86_64 only (the Sui and Walrus checksums
# are for the x86_64 archives).
ARG FOUNDRY_IMAGE
ARG ANCHOR_IMAGE

FROM ${FOUNDRY_IMAGE} AS foundry

# Base: OtterSec's Anchor image (Ubuntu 22.04, rustc, anchor-cli, agave-install).
FROM ${ANCHOR_IMAGE}
ARG ANCHOR_VERSION
ARG SOLANA_VERSION
ARG NODE_VERSION
ARG PNPM_VERSION
ARG SUI_RELEASE
ARG SUI_RELEASE_SHA256_LINUX_X86_64
ARG WALRUS_RELEASE
ARG WALRUS_RELEASE_SHA256_LINUX_X86_64

SHELL ["/bin/bash", "-o", "pipefail", "-c"]
ENV PATH=/root/.cargo/bin:/root/.local/share/solana/install/active_release/bin:/opt/node/bin:$PATH

# Foundry: the binaries from the pinned Foundry image.
COPY --from=foundry /usr/local/bin/forge /usr/local/bin/cast /usr/local/bin/anvil /usr/local/bin/chisel /usr/local/bin/

# Solana: the release Anchor.toml asks for.
RUN agave-install init "${SOLANA_VERSION}" && solana --version && anchor --version | grep -q "${ANCHOR_VERSION}"

# Sui and Walrus: release archives, checked against the pinned sha256 before use.
RUN set -eux; tmp="$(mktemp -d)"; cd "$tmp"; \
    curl -fSL --retry 5 --retry-all-errors -o sui.tgz "https://github.com/MystenLabs/sui/releases/download/${SUI_RELEASE}/sui-${SUI_RELEASE}-ubuntu-x86_64.tgz"; \
    echo "${SUI_RELEASE_SHA256_LINUX_X86_64}  sui.tgz" | sha256sum -c -; \
    tar -xzf sui.tgz ./sui 2>/dev/null || tar -xzf sui.tgz sui; install -m 0755 sui /usr/local/bin/sui; \
    curl -fSL --retry 5 --retry-all-errors -o walrus.tgz "https://github.com/MystenLabs/walrus/releases/download/${WALRUS_RELEASE}/walrus-${WALRUS_RELEASE}-ubuntu-x86_64.tgz"; \
    echo "${WALRUS_RELEASE_SHA256_LINUX_X86_64}  walrus.tgz" | sha256sum -c -; \
    tar -xzf walrus.tgz ./walrus 2>/dev/null || tar -xzf walrus.tgz walrus; install -m 0755 walrus /usr/local/bin/walrus; \
    cd /; rm -rf "$tmp"; sui --version; walrus --version

# Node and pnpm, as the workspace pins them. The archive is checked against nodejs.org's SHASUMS256.
RUN set -eux; tmp="$(mktemp -d)"; cd "$tmp"; f="node-v${NODE_VERSION}-linux-x64.tar.xz"; \
    curl -fsSLO "https://nodejs.org/dist/v${NODE_VERSION}/${f}"; \
    curl -fsSL "https://nodejs.org/dist/v${NODE_VERSION}/SHASUMS256.txt" | grep " ${f}\$" | sha256sum -c -; \
    mkdir -p /opt/node; tar -xJf "$f" -C /opt/node --strip-components=1; cd /; rm -rf "$tmp"; \
    npm install -g "pnpm@${PNPM_VERSION}"; node --version; pnpm --version

WORKDIR /workspaces/pikorua
