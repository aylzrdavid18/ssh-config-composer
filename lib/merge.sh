#!/usr/bin/env bash
# shellcheck shell=bash

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

trim() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

strip_quotes() {
  printf '%s' "$1" | tr -d '\"' | tr -d "'"
}

declare -a ORDER=()
declare -A FRAG_LINES=()
declare -A FRAG_SEEN=()

parse_order() {
  local raw="$1" item
  local -a parts
  ORDER=()
  raw="$(printf '%s' "$raw" | tr -d '[]')"
  IFS=',' read -r -a parts <<< "$raw"
  for item in "${parts[@]}"; do
    item="$(trim "$item")"
    item="$(strip_quotes "$item")"
    [[ -n "$item" ]] && ORDER+=("$item")
  done
}

load_config() {
  local file="$1" line section="" key value
  ORDER=()
  FRAG_LINES=()
  FRAG_SEEN=()
  [[ -f "$file" ]] || die "config not found: $file"
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"
    line="$(trim "$line")"
    [[ -z "$line" ]] && continue
    if [[ "$line" == order* ]]; then
      parse_order "${line#*=}"
      continue
    fi
    if [[ "$line" == "[fragments."*"]" ]]; then
      section="${line#"[fragments."}"
      section="${section%"]"}"
      FRAG_SEEN["$section"]=1
      continue
    fi
    if [[ "$line" == *=* ]]; then
      [[ -n "$section" ]] || die "key outside fragment: $line"
      key="$(trim "${line%%=*}")"
      value="$(trim "${line#*=}")"
      [[ "$key" =~ ^[A-Za-z][A-Za-z0-9]*$ ]] || die "invalid key: $key"
      value="$(strip_quotes "$value")"
      FRAG_LINES["$section"]+="${key} ${value}"$'\n'
      continue
    fi
    die "unsupported line: $line"
  done < "$file"
  (( ${#ORDER[@]} > 0 )) || die "order is empty"
  local name
  for name in "${ORDER[@]}"; do
    [[ -n "${FRAG_SEEN[$name]:-}" ]] || die "order references unknown fragment: $name"
  done
}

validate_config() {
  local name
  for name in "${ORDER[@]}"; do
    [[ -n "${FRAG_SEEN[$name]:-}" ]] || die "unknown fragment: $name"
    [[ -n "${FRAG_LINES[$name]:-}" ]] || die "fragment has no keys: $name"
    grep -q '^Host[[:space:]]' <<< "${FRAG_LINES[$name]}" || die "fragment missing Host: $name"
  done
}

render_config() {
  validate_config
  local name
  for name in "${ORDER[@]}"; do
    printf '# fragment: %s\n' "$name"
    printf '%s' "${FRAG_LINES[$name]}"
    printf '\n'
  done
}

render_json() {
  validate_config
  local name line first=1 first_line
  printf '{"order":['
  for name in "${ORDER[@]}"; do
    (( first )) || printf ','
    first=0
    printf '"%s"' "$name"
  done
  printf '],"fragments":{'
  first=1
  for name in "${ORDER[@]}"; do
    (( first )) || printf ','
    first=0
    printf '"%s":[' "$name"
    first_line=1
    while IFS= read -r line; do
      [[ -z "$line" ]] && continue
      (( first_line )) || printf ','
      first_line=0
      printf '"%s"' "$line"
    done <<< "${FRAG_LINES[$name]}"
    printf ']'
  done
  printf '}}\n'
}
