#!/usr/bin/env bash

PROJECT_NAME="headless-proton-bridge-installer"
SERVICE_NAME="proton-bridge.service"
SERVICE_USER="proton-bridge"
SERVICE_GROUP="proton-bridge"
SERVICE_HOME="/var/lib/proton-bridge"
SOURCE_DIR="/usr/local/src/proton-bridge"
RELEASE_ROOT="/opt/proton-bridge/releases"
ACTIVE_LINK="/usr/local/bin/proton-bridge"
UNIT_PATH="/etc/systemd/system/$SERVICE_NAME"
STATE_FILE="/etc/headless-proton-bridge-installer.conf"
UPSTREAM_REPO="https://github.com/ProtonMail/proton-bridge.git"

log() { printf '[INFO] %s\n' "$*"; }
warn() { printf '[WARN] %s\n' "$*" >&2; }
die() { printf '[ERROR] %s\n' "$*" >&2; exit 1; }

require_linux() { [[ "$(uname -s)" == Linux ]] || die "This installer only runs on Linux."; }
require_root() { (( EUID == 0 )) || die "This operation must be run with sudo."; }
require_systemd() {
  command -v systemctl >/dev/null 2>&1 || die "systemctl is missing."
  [[ -d /run/systemd/system ]] || die "systemd does not appear to be active."
}

confirm_exact() {
  local expected="$1" prompt="$2" answer
  printf '%s\nType %s to continue: ' "$prompt" "$expected"
  read -r answer
  [[ "$answer" == "$expected" ]] || die "Cancelled."
}

version_ge() {
  local have="$1" need="$2"
  [[ "$(printf '%s\n%s\n' "$need" "$have" | sort -V | head -n1)" == "$need" ]]
}

load_state() {
  [[ -r "$STATE_FILE" ]] || die "State file not found: $STATE_FILE"
  # shellcheck disable=SC1090
  source "$STATE_FILE"
}

write_state() {
  local tmp
  tmp="$(mktemp)"
  {
    printf 'BRIDGE_TAG=%q\n' "$BRIDGE_TAG"
    printf 'BRIDGE_VERSION=%q\n' "$BRIDGE_VERSION"
    printf 'NETWORK_MODE=%q\n' "$NETWORK_MODE"
    printf 'BIND_HOST=%q\n' "$BIND_HOST"
    printf 'ALLOWED_CIDR=%q\n' "${ALLOWED_CIDR:-}"
    printf 'IMAP_PORT=%q\n' "${IMAP_PORT:-1143}"
    printf 'SMTP_PORT=%q\n' "${SMTP_PORT:-1025}"
    printf 'FIREWALL_ZONE=%q\n' "${FIREWALL_ZONE:-}"
  } > "$tmp"
  install -o root -g root -m 0644 "$tmp" "$STATE_FILE"
  rm -f "$tmp"
}
