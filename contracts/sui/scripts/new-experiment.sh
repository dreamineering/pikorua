#!/usr/bin/env bash
# Scaffolds a throwaway experiment wired to the harness:
#   move/experiments/<name>/      Move package (implicit framework deps, one test)
#   experiments-ts/<name>/        TS spike with exact @mysten pins and a localnet smoke run
#
#   new-experiment.sh <snake_case_name>
source "$(dirname "${BASH_SOURCE[0]}")/lib/harness.sh"

name="${1:-}"
[[ "$name" =~ ^[a-z][a-z0-9_]*$ ]] || die "usage: new-experiment.sh <snake_case_name>"
move_dir="$SUI_ROOT/move/experiments/$name"
ts_dir="$SUI_ROOT/experiments-ts/$name"
[[ -e "$move_dir" || -e "$ts_dir" ]] && die "experiment $name already exists"

templates="$SUI_ROOT/scripts/templates/experiment"
render() { sed -e "s/__NAME__/$name/g" -e "s/__MYSTEN_SUI__/$MYSTEN_SUI_NPM/g" "$1" >"$2"; }

mkdir -p "$move_dir/sources" "$move_dir/tests" "$ts_dir/src"
render "$templates/Move.toml" "$move_dir/Move.toml"
render "$templates/module.move" "$move_dir/sources/$name.move"
render "$templates/module_tests.move" "$move_dir/tests/${name}_tests.move"
printf 'build/\n' >"$move_dir/.gitignore"
render "$templates/package.json.tmpl" "$ts_dir/package.json"
render "$templates/smoke.ts" "$ts_dir/src/smoke.ts"
render "$templates/FINDINGS.md" "$ts_dir/FINDINGS.md"
printf 'node_modules/\n' >"$ts_dir/.gitignore"
cp "$SUI_ROOT/experiments-ts/harness.ts" "$ts_dir/src/harness.ts"

log "created ${move_dir#"$SUI_ROOT"/} and ${ts_dir#"$SUI_ROOT"/}"
cat >&2 <<NEXT
next:
  pnpm nx run sui:move-test --args=move/experiments/$name
  pnpm nx run sui:localnet-up && pnpm nx run sui:fund
  pnpm nx run sui:publish --args=move/experiments/$name
  cd contracts/sui/experiments-ts/$name && pnpm install --ignore-workspace && pnpm smoke
NEXT
