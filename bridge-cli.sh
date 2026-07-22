#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"
# shellcheck source=lib/keychain.sh
source "$SCRIPT_DIR/lib/keychain.sh"

require_root
[[ -x "$ACTIVE_LINK" ]] || die "Bridge binary not found: $ACTIVE_LINK"
id "$SERVICE_USER" >/dev/null 2>&1 || die "Service user does not exist."

WAS_ACTIVE=0
if systemctl is-active --quiet "$SERVICE_NAME"; then
  WAS_ACTIVE=1
  systemctl stop "$SERVICE_NAME"
fi

restore_service() {
  if (( WAS_ACTIVE )); then systemctl start "$SERVICE_NAME" || true; fi
}
trap restore_service EXIT

as_bridge_user "$ACTIVE_LINK" --cli
