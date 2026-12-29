#!/usr/bin/env bash
# shellcheck shell=bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN="$ROOT/bin/ssh-config-build"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() {
  printf 'not ok: %s\n' "$*" >&2
  exit 1
}

pass() {
  printf 'ok: %s\n' "$*"
}

"$BIN" --config "$ROOT/conf/hosts.toml" --output "$TMP/ssh_config"
[[ -s "$TMP/ssh_config" ]] || fail "empty output"
grep -q '^# fragment: base$' "$TMP/ssh_config" || fail "missing base marker"
grep -q '^# fragment: work$' "$TMP/ssh_config" || fail "missing work marker"
grep -q '^# fragment: lab$' "$TMP/ssh_config" || fail "missing lab marker"
grep -Fq 'Host *' "$TMP/ssh_config" || fail "missing base host"
grep -Fq 'Host git-work' "$TMP/ssh_config" || fail "missing work host"
grep -Fq 'ProxyJump bastion' "$TMP/ssh_config" || fail "missing lab proxy"

base_line="$(grep -n '^# fragment: base$' "$TMP/ssh_config" | cut -d: -f1)"
work_line="$(grep -n '^# fragment: work$' "$TMP/ssh_config" | cut -d: -f1)"
lab_line="$(grep -n '^# fragment: lab$' "$TMP/ssh_config" | cut -d: -f1)"
(( base_line < work_line && work_line < lab_line )) || fail "fragment order"

"$BIN" --config "$ROOT/conf/hosts.toml" --check > "$TMP/check.txt"
grep -q '^ok: ' "$TMP/check.txt" || fail "missing check output"

"$BIN" --config "$ROOT/conf/hosts.toml" --json > "$TMP/inventory.json"
grep -Fq '"order":["base","work","lab"]' "$TMP/inventory.json" || fail "json order"
grep -Fq '"fragments":{' "$TMP/inventory.json" || fail "json fragments"
grep -Fq '"fragments":{"base":[' "$TMP/inventory.json" || fail "json base key"

"$BIN" --config "$ROOT/conf/hosts.toml" --output "$TMP/a"
"$BIN" --config "$ROOT/conf/hosts.toml" --output "$TMP/b"
cmp -s "$TMP/a" "$TMP/b" || fail "output not idempotent"

cat > "$TMP/bad.toml" <<'EOF'
order = ['base', 'missing']

[fragments.base]
Host = '*'
EOF
if "$BIN" --config "$TMP/bad.toml" --check > "$TMP/bad.out" 2> "$TMP/bad.err"; then
  fail "unknown fragment accepted"
fi
grep -q 'unknown fragment' "$TMP/bad.err" || fail "unexpected error text"

if "$BIN" --unknown > "$TMP/opt.out" 2> "$TMP/opt.err"; then
  fail "unknown option accepted"
fi
grep -q 'unknown option' "$TMP/opt.err" || fail "unexpected option error"

pass "all checks"
