#!/usr/bin/env bash

as_bridge_user() {
  runuser -u "$SERVICE_USER" -- env \
    HOME="$SERVICE_HOME" \
    GNUPGHOME="$SERVICE_HOME/.gnupg" \
    PASSWORD_STORE_DIR="$SERVICE_HOME/.password-store" \
    XDG_CONFIG_HOME="$SERVICE_HOME/.config" \
    XDG_CACHE_HOME="$SERVICE_HOME/.cache" \
    XDG_DATA_HOME="$SERVICE_HOME/.local/share" \
    "$@"
}

ensure_service_account() {
  local nologin
  nologin="$(command -v nologin || true)"
  nologin="${nologin:-/usr/sbin/nologin}"

  getent group "$SERVICE_GROUP" >/dev/null || groupadd --system "$SERVICE_GROUP"
  if ! id "$SERVICE_USER" >/dev/null 2>&1; then
    useradd --system --gid "$SERVICE_GROUP" --home-dir "$SERVICE_HOME" \
      --create-home --shell "$nologin" "$SERVICE_USER"
  fi

  install -d -o "$SERVICE_USER" -g "$SERVICE_GROUP" -m 0700 \
    "$SERVICE_HOME" "$SERVICE_HOME/.gnupg" "$SERVICE_HOME/.password-store" \
    "$SERVICE_HOME/.config" "$SERVICE_HOME/.cache" "$SERVICE_HOME/.local/share"
}

initialize_pass_keychain() {
  local fingerprint
  log "Checking the Proton Bridge service GPG key."
  fingerprint="$(
    as_bridge_user gpg --batch --with-colons --list-secret-keys \
      'Proton Bridge Service' 2>/dev/null |
      awk -F: '$1 == "fpr" {print $10; exit}' || true
  )"

  if [[ -z "$fingerprint" ]]; then
    log "Creating a dedicated GPG key for the Proton Bridge service."
    as_bridge_user gpg --batch --pinentry-mode loopback --passphrase '' --quick-gen-key \
      'Proton Bridge Service <proton-bridge@localhost>' default default never
    fingerprint="$(as_bridge_user gpg --batch --with-colons --list-secret-keys \
      'Proton Bridge Service' | awk -F: '$1 == "fpr" {print $10; exit}')"
  fi

  [[ -n "$fingerprint" ]] || die "Failed to create the service GPG key."
  if [[ ! -f "$SERVICE_HOME/.password-store/.gpg-id" ]]; then
    log "Initializing the pass keychain for Proton Bridge."
    as_bridge_user pass init "$fingerprint"
  fi
}
