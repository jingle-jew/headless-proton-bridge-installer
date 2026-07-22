#!/usr/bin/env bash

select_network_mode() {
  cat <<'MENU'

Network mode:
  1) Localhost only — recommended
  2) Private tunnel — recommended; Bridge remains on localhost
  3) Direct LAN — unsupported; private IP and source-restricted firewalld rules
MENU

  local choice
  read -r -p "Select [1]: " choice
  choice="${choice:-1}"

  case "$choice" in
    1)
      NETWORK_MODE="localhost"
      BIND_HOST="127.0.0.1"
      ;;
    2)
      NETWORK_MODE="tunnel"
      BIND_HOST="127.0.0.1"
      ;;
    3)
      NETWORK_MODE="lan"
      confirm_exact "EXPOSE-LAN" \
        "Direct LAN exposure is unsupported by Proton and changes Bridge's security assumptions."

      read -r -p "Private IPv4 address to bind Bridge to: " BIND_HOST
      python3 - "$BIND_HOST" <<'PY' || die "The bind address must be a private, non-loopback IPv4 address."
import ipaddress
import sys
ip = ipaddress.ip_address(sys.argv[1])
if ip.version != 4 or not ip.is_private or ip.is_loopback:
    raise SystemExit(1)
PY

      read -r -p "Allowed client CIDR, for example 10.0.0.0/24: " ALLOWED_CIDR
      python3 - "$ALLOWED_CIDR" <<'PY' || die "Invalid or non-private source CIDR."
import ipaddress
import sys
net = ipaddress.ip_network(sys.argv[1], strict=False)
if net.version != 4 or not net.is_private:
    raise SystemExit(1)
PY

      IMAP_PORT=1143
      SMTP_PORT=1025
      warn "LAN firewall rules will use Bridge's default ports: IMAP 1143 and SMTP 1025."
      ;;
    *) die "Invalid network mode." ;;
  esac
}

patch_bind_host() {
  local tree file
  tree="$1"
  file="$tree/internal/constants/constants.go"
  [[ -f "$file" ]] || die "Upstream constants file not found: $file"

  if [[ "$BIND_HOST" == "127.0.0.1" ]]; then
    grep -q 'Host = "127\.0\.0\.1"' "$file" ||
      die "The expected upstream localhost constant was not found."
    return
  fi

  [[ "$(grep -c 'Host = "127\.0\.0\.1"' "$file")" == 1 ]] ||
    die "Expected exactly one upstream Host constant."
  sed -i "s/Host = \"127\\.0\\.0\\.1\"/Host = \"$BIND_HOST\"/" "$file"
  grep -Fq "Host = \"$BIND_HOST\"" "$file" || die "Failed to patch the bind address."
}

configure_firewall() {
  [[ "$NETWORK_MODE" == lan ]] || return 0
  command -v firewall-cmd >/dev/null 2>&1 || die "Direct LAN mode requires firewalld."
  systemctl is-active --quiet firewalld || die "Direct LAN mode requires active firewalld."

  FIREWALL_ZONE="$(firewall-cmd --get-default-zone)"
  local imap_rule smtp_rule
  imap_rule="rule family=ipv4 source address=$ALLOWED_CIDR port port=$IMAP_PORT protocol=tcp accept"
  smtp_rule="rule family=ipv4 source address=$ALLOWED_CIDR port port=$SMTP_PORT protocol=tcp accept"
  firewall-cmd --permanent --zone="$FIREWALL_ZONE" --add-rich-rule="$imap_rule"
  firewall-cmd --permanent --zone="$FIREWALL_ZONE" --add-rich-rule="$smtp_rule"
  firewall-cmd --reload
}

remove_firewall_rules() {
  [[ "${NETWORK_MODE:-}" == lan ]] || return 0
  command -v firewall-cmd >/dev/null 2>&1 || return 0
  [[ -n "${FIREWALL_ZONE:-}" && -n "${ALLOWED_CIDR:-}" ]] || return 0
  local imap_rule smtp_rule
  imap_rule="rule family=ipv4 source address=$ALLOWED_CIDR port port=$IMAP_PORT protocol=tcp accept"
  smtp_rule="rule family=ipv4 source address=$ALLOWED_CIDR port port=$SMTP_PORT protocol=tcp accept"
  firewall-cmd --permanent --zone="$FIREWALL_ZONE" --remove-rich-rule="$imap_rule" || true
  firewall-cmd --permanent --zone="$FIREWALL_ZONE" --remove-rich-rule="$smtp_rule" || true
  firewall-cmd --reload || true
}
