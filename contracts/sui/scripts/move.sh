#!/usr/bin/env bash
# Runs `sui move <build|test|lint>` across every buildable package, skipping
# entries in quarantine.txt. Exits non-zero if any non-quarantined package fails.
#
#   move.sh build|test|lint [package-dir...]
source "$(dirname "${BASH_SOURCE[0]}")/lib/harness.sh"

action="${1:-}"; shift || true
case "$action" in
  build) args=(build) ;;
  test) args=(test) ;;
  lint) args=(build --lint) ;;
  *) die "usage: move.sh build|test|lint [package-dir...]" ;;
esac

quarantined() {
  grep -E -v '^\s*(#|$)' "$SUI_ROOT/quarantine.txt" 2>/dev/null | awk '{print $1}' | grep -qxF "$1"
}

require_client

if [[ $# -gt 0 ]]; then packages=("$@"); else mapfile -t packages < <(move_packages); fi

failed=() skipped=()
for pkg in "${packages[@]}"; do
  pkg="${pkg#"$SUI_ROOT"/}"
  if [[ $# -eq 0 ]] && quarantined "$pkg"; then skipped+=("$pkg"); continue; fi
  log "$action $pkg"
  if ! sui_cli move "${args[@]}" --build-env "${SUI_BUILD_ENV:-testnet}" --path "$SUI_ROOT/$pkg"; then
    failed+=("$pkg")
  fi
done

(( ${#skipped[@]} )) && log "skipped (quarantine.txt): ${skipped[*]}"
(( ${#failed[@]} )) && die "$action failed: ${failed[*]}"
log "$action ok: $(( ${#packages[@]} - ${#skipped[@]} )) package(s)"
