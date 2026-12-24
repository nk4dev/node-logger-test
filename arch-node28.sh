#!/usr/bin/env bash
set -euo pipefail

ACTION="${1:-run}"
VERSION="${2:-latest}"
ENTRY="${3:-./index.mjs}"

resolve_latest_v28_nightly() {
  local tag
  tag="$(
    curl -fsSL --retry 3 "https://nodejs.org/download/nightly/" \
      | grep -oE 'v28\.0\.0-nightly[0-9a-f]+' \
      | sort -u \
      | tail -n 1
  )"
  if [[ -z "$tag" ]]; then
    echo "Error: failed to resolve latest v28 nightly tag." >&2
    exit 1
  fi
  printf '%s\n' "$tag"
}

if [[ "$VERSION" == "latest" || "$VERSION" == "v28-nightly" ]]; then
  TAG="$(resolve_latest_v28_nightly)"
else
  VERSION="${VERSION#v}"
  TAG="v${VERSION}"
fi

BASE_ROOT="${XDG_CACHE_HOME:-$HOME/.cache}/node28-nightly-box"
VER_ROOT="${BASE_ROOT}/${TAG}"
EXTRACT_DIR="${VER_ROOT}/runtime"
EXTRACTED_MARKER="${EXTRACT_DIR}/.extracted"

TAR_NAME="node-${TAG}-linux-x64.tar.xz"
if [[ "$TAG" == *"-nightly"* ]]; then
  DIST_DIR_URL="https://nodejs.org/download/nightly/${TAG}"
else
  DIST_DIR_URL="https://nodejs.org/dist/${TAG}"
fi
TAR_URL="${DIST_DIR_URL}/${TAR_NAME}"
SHASUMS_URL="${DIST_DIR_URL}/SHASUMS256.txt"
TAR_PATH="${VER_ROOT}/${TAR_NAME}"
PART_PATH="${TAR_PATH}.part"

case "$ACTION" in
  remove|delete|rm)
    if [[ -d "$VER_ROOT" ]]; then
      rm -rf "$VER_ROOT"
      echo "Removed: $VER_ROOT"
    else
      echo "Not found: $VER_ROOT"
    fi
    exit 0
    ;;
  clean-all)
    if [[ -d "$BASE_ROOT" ]]; then
      rm -rf "$BASE_ROOT"
      echo "Deleted all: $BASE_ROOT"
    fi
    exit 0
    ;;
  run)
    ;;
  *)
    echo "Usage: $0 {run|remove|clean-all} [version|latest] [entry]" >&2
    exit 1
    ;;
esac

cleanup_part() {
  rm -f "$PART_PATH"
}
trap cleanup_part EXIT

check_remote_archive() {
  local status size
  # 1. URL実在・サイズ確認（HEADが拒否されるミラー向けに Range GET もフォールバック）
  status="$(curl -fsSL -o /dev/null -w '%{http_code}' --head "$TAR_URL" || true)"
  if [[ "$status" != "200" ]]; then
    curl -fsSL -r 0-0 -o /dev/null -w '%{http_code}' "$TAR_URL" | grep -q '^20[06]$'
  fi

  size="$(curl -fsSLI "$TAR_URL" | awk -F': ' 'tolower($1)=="content-length"{gsub("\r","",$2); print $2}' | tail -n 1 || true)"
  if [[ -n "$size" && "$size" -lt 1000000 ]]; then
    echo "Error: archive Content-Length looks too small (${size} bytes): $TAR_URL" >&2
    return 1
  fi
}

verify_archive() {
  local file="$1"
  local expected_sha=""

  # 2. xz ストリーム整合性チェック
  xz -t "$file"

  # SHASUMS256.txt が取得できる場合のみ SHA-256 も照合
  if expected_sha="$(curl -fsSL "$SHASUMS_URL" 2>/dev/null | awk -v name="$TAR_NAME" '$2 == name {print $1}' | head -n 1)" && [[ -n "$expected_sha" ]]; then
    if command -v sha256sum >/dev/null 2>&1; then
      echo "${expected_sha}  ${file}" | sha256sum -c --status
    elif command -v shasum >/dev/null 2>&1; then
      echo "${expected_sha}  ${file}" | shasum -a 256 -c --status
    fi
  fi
}

mkdir -p "$EXTRACT_DIR"

if [[ -f "$TAR_PATH" ]]; then
  if ! verify_archive "$TAR_PATH"; then
    echo "Cache corrupted, removing: $TAR_PATH" >&2
    rm -f "$TAR_PATH"
    rm -f "$EXTRACTED_MARKER"
  fi
fi

if [[ ! -f "$TAR_PATH" ]]; then
  check_remote_archive
  echo "Downloading: $TAR_URL"
  curl -fL --retry 3 --retry-delay 2 -o "$PART_PATH" "$TAR_URL"
  verify_archive "$PART_PATH"
  mv -f "$PART_PATH" "$TAR_PATH"
fi

if [[ ! -f "$EXTRACTED_MARKER" ]]; then
  rm -rf "${EXTRACT_DIR:?}"/* "${EXTRACT_DIR:?}"/.[!.]* "${EXTRACT_DIR:?}"/..?* 2>/dev/null || true
  tar -xf "$TAR_PATH" -C "$EXTRACT_DIR" --strip-components=1
  touch "$EXTRACTED_MARKER"
fi

NODE_BIN="${EXTRACT_DIR}/bin/node"
NODE_DIR="$(dirname "$NODE_BIN")"
export PATH="${NODE_DIR}:${PATH}"

echo "Using: $("$NODE_BIN" -v) ($NODE_BIN)"
"$NODE_BIN" --experimental-logger "$ENTRY"
