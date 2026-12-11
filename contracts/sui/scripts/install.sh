#!/usr/bin/env bash
# Installs the pinned Sui and Walrus CLIs into ~/.local/share/pikorua/.
# Skips a download when the binary on PATH already matches the pin.
#
#   install.sh [--force] [sui|walrus]
SUI_NO_CONTAINER=1  # install means a native binary, never the image fallback
source "$(dirname "${BASH_SOURCE[0]}")/lib/harness.sh"

force=''
[[ "${1:-}" == "--force" ]] && { force=1; shift; }
want="${1:-all}"

[[ "$(uname -s)-$(uname -m)" == "Linux-x86_64" ]] ||
  die "only Linux x86_64 is automated; install $SUI_RELEASE and $WALRUS_RELEASE by hand into $SUI_INSTALL_DIR and $WALRUS_INSTALL_DIR"

# fetch_tool <name> <release> <asset> <url> <sha256> <install-dir> <member>
fetch_tool() {
  local name="$1" release="$2" asset="$3" url="$4" sha="$5" dir="$6" member="$7"
  local tmp; tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' RETURN

  log "downloading $asset"
  curl -fL --retry 3 -o "$tmp/$asset" "$url"
  echo "$sha  $tmp/$asset" | sha256sum -c --quiet - || die "checksum mismatch for $asset"

  tar -xzf "$tmp/$asset" -C "$tmp" "./$member" 2>/dev/null || tar -xzf "$tmp/$asset" -C "$tmp" "$member"
  mkdir -p "$dir"
  install -m 0755 "$tmp/$member" "$dir/$member"
  log "installed $("$dir/$member" --version </dev/null) at $dir/$member"
}

if [[ "$want" == "all" || "$want" == "sui" ]]; then
  if [[ -z "$force" ]] && (resolve_sui_bin) 2>/dev/null; then
    resolve_sui_bin
    log "sui $SUI_CLI_VERSION already available: $SUI_BIN"
  else
    fetch_tool sui "$SUI_RELEASE" "sui-$SUI_RELEASE-ubuntu-x86_64.tgz" \
      "https://github.com/MystenLabs/sui/releases/download/$SUI_RELEASE/sui-$SUI_RELEASE-ubuntu-x86_64.tgz" \
      "$SUI_RELEASE_SHA256_LINUX_X86_64" "$SUI_INSTALL_DIR" sui
  fi
fi

if [[ "$want" == "all" || "$want" == "walrus" ]]; then
  if [[ -z "$force" ]] && (resolve_walrus_bin) 2>/dev/null; then
    resolve_walrus_bin
    log "walrus $WALRUS_CLI_VERSION already available: $WALRUS_BIN"
  else
    # The archive also ships walrus-node, walrus-deploy and walrus-upload-relay;
    # only the client is extracted.
    fetch_tool walrus "$WALRUS_RELEASE" "walrus-$WALRUS_RELEASE-ubuntu-x86_64.tgz" \
      "https://github.com/MystenLabs/walrus/releases/download/$WALRUS_RELEASE/walrus-$WALRUS_RELEASE-ubuntu-x86_64.tgz" \
      "$WALRUS_RELEASE_SHA256_LINUX_X86_64" "$WALRUS_INSTALL_DIR" walrus
  fi
fi
