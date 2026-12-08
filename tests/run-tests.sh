#!/usr/bin/env bash
# Checks for the TOML reader and cleanup helpers.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# shellcheck source=../lib/cleanup.sh
. "$ROOT_DIR/lib/cleanup.sh"

FAILURES=0

check_equal() {
  local label="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    printf 'ok - %s\n' "$label"
  else
    printf 'not ok - %s (want %s, got %s)\n' "$label" "$expected" "$actual"
    FAILURES=$((FAILURES + 1))
  fi
}

check_true() {
  local label="$1"
  shift
  if "$@"; then
    printf 'ok - %s\n' "$label"
  else
    printf 'not ok - %s\n' "$label"
    FAILURES=$((FAILURES + 1))
  fi
}

check_false() {
  local label="$1"
  shift
  if "$@"; then
    printf 'not ok - %s\n' "$label"
    FAILURES=$((FAILURES + 1))
  else
    printf 'ok - %s\n' "$label"
  fi
}

CONFIG="$ROOT_DIR/config/prune.toml"

check_equal "runtime.docker_bin" "docker" "$(read_config "$CONFIG" runtime docker_bin)"
check_equal "retention.keep_images" "3" "$(read_config "$CONFIG" retention keep_images)"
check_equal "retention.keep_containers" "2" "$(read_config "$CONFIG" retention keep_containers)"
check_equal "safety.require_confirmation" "true" "$(read_config "$CONFIG" safety require_confirmation)"
check_equal "unknown key is empty" "" "$(read_config "$CONFIG" retention missing_key)"
check_equal "unknown section is empty" "" "$(read_config "$CONFIG" nowhere keep_images)"

check_true "is_uint accepts digits" is_uint 12
check_false "is_uint rejects text" is_uint twelve
check_true "is_bool accepts true" is_bool true
check_false "is_bool rejects yes" is_bool yes

load_config "$CONFIG"
check_equal "loaded docker bin" "docker" "$DOCKER_BIN"
check_equal "loaded keep images" "3" "$KEEP_IMAGES"

STUB_DIR="$(mktemp -d)"
trap 'rm -rf "$STUB_DIR"' EXIT

cat > "$STUB_DIR/docker" <<'STUB'
#!/usr/bin/env bash
case "$1" in
  images) printf 'sha256:aaa\nsha256:bbb\n' ;;
  ps) printf 'ctr-1\n' ;;
  rmi) printf 'removed image %s\n' "$2" ;;
  rm) printf 'removed container %s\n' "$2" ;;
esac
STUB
chmod +x "$STUB_DIR/docker"

DOCKER_BIN="$STUB_DIR/docker"

check_equal "image count" "2" "$(count_lines "$(collect_dangling_images)")"
check_equal "container count" "1" "$(count_lines "$(collect_stopped_containers)")"
check_equal "apply_keep drops kept images" "sha256:bbb" "$(apply_keep "$(collect_dangling_images)" 1)"
check_equal "apply_keep with zero keeps all" "sha256:aaa" "$(apply_keep "sha256:aaa" 0)"

cat > "$STUB_DIR/zero.toml" <<'TOML'
[retention]
keep_images = 0
keep_containers = 0
TOML

load_config "$STUB_DIR/zero.toml"
check_equal "zero keep images loads" "0" "$KEEP_IMAGES"
check_equal "zero keep containers loads" "0" "$KEEP_CONTAINERS"
check_equal "zero keep images keeps all ids" "sha256:aaa" "$(apply_keep "sha256:aaa" "$KEEP_IMAGES")"

if [ "$FAILURES" -ne 0 ]; then
  printf '%s checks failed\n' "$FAILURES"
  exit 1
fi

printf 'all checks passed\n'
