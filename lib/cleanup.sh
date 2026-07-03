#!/usr/bin/env bash
# Shared helpers for the docker-prune entry point.

set -o pipefail

log() {
  printf '[docker-prune] %s\n' "$*" >&2
}

die() {
  log "error: $*"
  exit 1
}

is_uint() {
  case "$1" in
    ''|*[!0-9]*) return 1 ;;
  esac
  return 0
}

is_bool() {
  case "$1" in
    true|false) return 0 ;;
    *) return 1 ;;
  esac
}

# read_config <file> <section> <key>
read_config() {
  local file="$1" section="$2" key="$3"
  [ -f "$file" ] || return 1
  awk -v want_section="$section" -v want_key="$key" '
    /^[[:space:]]*#/ { next }
    /^[[:space:]]*$/ { next }
    /^[[:space:]]*\[/ {
      header = $0
      gsub(/[^A-Za-z0-9_.-]/, "", header)
      current = header
      next
    }
    {
      if (current != want_section) { next }
      eq = index($0, "=")
      if (eq == 0) { next }
      name = substr($0, 1, eq - 1)
      gsub(/[[:space:]]/, "", name)
      if (name != want_key) { next }
      value = substr($0, eq + 1)
      sub(/#.*/, "", value)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
      gsub(/^"|"$/, "", value)
      print value
      exit
    }
  ' "$file"
}

# load_config <file>
load_config() {
  local file="$1"
  [ -f "$file" ] || die "config file not found: $file"

  CONFIG_FILE="$file"
  DOCKER_BIN="$(read_config "$file" runtime docker_bin)"
  KEEP_IMAGES="$(read_config "$file" retention keep_images)"
  KEEP_CONTAINERS="$(read_config "$file" retention keep_containers)"
  REQUIRE_CONFIRM="$(read_config "$file" safety require_confirmation)"

  : "${DOCKER_BIN:=docker}"
  : "${KEEP_IMAGES:=3}"
  : "${KEEP_CONTAINERS:=2}"
  : "${REQUIRE_CONFIRM:=true}"

  is_uint "$KEEP_IMAGES" || die "retention.keep_images must be a non-negative integer"
  is_uint "$KEEP_CONTAINERS" || die "retention.keep_containers must be a non-negative integer"
  is_bool "$REQUIRE_CONFIRM" || die "safety.require_confirmation must be true or false"
}

collect_dangling_images() {
  "$DOCKER_BIN" images --filter "dangling=true" --quiet 2>/dev/null || true
}

collect_stopped_containers() {
  "$DOCKER_BIN" ps --filter "status=exited" --quiet 2>/dev/null || true
}

count_lines() {
  if [ -z "$1" ]; then
    printf '0'
    return 0
  fi
  printf '%s\n' "$1" | grep -c .
}

# apply_keep <ids> <keep>
apply_keep() {
  local ids="$1" keep="$2"
  [ -n "$ids" ] || return 0
  printf '%s\n' "$ids" | tail -n "+$((keep + 1))"
}

report_plan() {
  local images="$1" containers="$2"
  printf 'dangling images: %s\n' "$(count_lines "$images")"
  printf 'stopped containers: %s\n' "$(count_lines "$containers")"
  printf 'keep images: %s\n' "$KEEP_IMAGES"
  printf 'keep containers: %s\n' "$KEEP_CONTAINERS"
}

confirm_prune() {
  local answer
  printf 'Remove these resources? [y/N] ' >&2
  read -r answer || answer=""
  case "$(printf '%s' "$answer" | tr '[:upper:]' '[:lower:]')" in
    y|yes) return 0 ;;
    *) return 1 ;;
  esac
}

remove_images() {
  local ids="$1" id
  [ -n "$ids" ] || return 0
  while IFS= read -r id; do
    [ -n "$id" ] || continue
    "$DOCKER_BIN" rmi "$id" >/dev/null
  done <<EOF
$ids
EOF
}

remove_containers() {
  local ids="$1" id
  [ -n "$ids" ] || return 0
  while IFS= read -r id; do
    [ -n "$id" ] || continue
    "$DOCKER_BIN" rm "$id" >/dev/null
  done <<EOF
$ids
EOF
}
