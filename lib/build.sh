#!/usr/bin/env bash

list_upstream_tags() {
  git ls-remote --tags --refs "$UPSTREAM_REPO" |
    awk -F/ '{print $3}' |
    grep -E '^(v|br-)[0-9]+\.[0-9]+\.[0-9]+$' |
    sort -Vr
}

select_bridge_tag() {
  local latest requested
  latest="$(list_upstream_tags | head -n1)"
  [[ -n "$latest" ]] || die "No Proton Bridge release tags were found."
  printf 'Latest detected Bridge tag: %s\n' "$latest"
  read -r -p "Release tag [$latest]: " requested
  BRIDGE_TAG="${requested:-$latest}"
  list_upstream_tags | grep -Fxq "$BRIDGE_TAG" || die "Unknown upstream tag: $BRIDGE_TAG"
  BRIDGE_VERSION="${BRIDGE_TAG#v}"
  BRIDGE_VERSION="${BRIDGE_VERSION#br-}"
}

prepare_source_tree() {
  local tag="$1"
  if [[ -d "$SOURCE_DIR/.git" ]]; then
    git -C "$SOURCE_DIR" fetch --tags --prune origin
  else
    rm -rf "$SOURCE_DIR"
    install -d -m 0755 "$(dirname "$SOURCE_DIR")"
    git clone "$UPSTREAM_REPO" "$SOURCE_DIR"
  fi
  git -C "$SOURCE_DIR" checkout --detach "$tag"
  git -C "$SOURCE_DIR" reset --hard "$tag"
  git -C "$SOURCE_DIR" clean -fdx
}

required_go_version() {
  local go_mod="$SOURCE_DIR/go.mod" version
  [[ -r "$go_mod" ]] || die "Upstream go.mod was not found."
  version="$(awk '
    $1 == "toolchain" && $2 ~ /^go[0-9]/ {sub(/^go/, "", $2); print $2; exit}
    $1 == "go" && $2 ~ /^[0-9]/ {fallback=$2}
    END {if (fallback != "") print fallback}
  ' "$go_mod" | head -n1)"
  [[ "$version" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || die "Could not determine the required Go version."
  printf '%s\n' "$version"
}

installed_go_version() {
  command -v go >/dev/null 2>&1 || return 1
  go version | awk '{sub(/^go/, "", $3); print $3}'
}

install_official_go() {
  local version="$1" filename tmp sha
  filename="go${version}.linux-amd64.tar.gz"
  tmp="$(mktemp -d)"
  curl -fsSL 'https://go.dev/dl/?mode=json&include=all' -o "$tmp/go.json"
  sha="$(python3 - "$tmp/go.json" "$filename" <<'PY'
import json, sys
with open(sys.argv[1], encoding='utf-8') as handle:
    releases = json.load(handle)
for release in releases:
    for item in release.get('files', []):
        if item.get('filename') == sys.argv[2]:
            print(item.get('sha256', ''))
            raise SystemExit
PY
)"
  [[ "$sha" =~ ^[0-9a-f]{64}$ ]] || die "Could not obtain the official Go SHA-256."
  curl -fL "https://go.dev/dl/$filename" -o "$tmp/$filename"
  printf '%s  %s\n' "$sha" "$tmp/$filename" | sha256sum -c -
  rm -rf /usr/local/go
  tar -C /usr/local -xzf "$tmp/$filename"
  ln -sfn /usr/local/go/bin/go /usr/local/bin/go
  ln -sfn /usr/local/go/bin/gofmt /usr/local/bin/gofmt
  rm -rf "$tmp"
}

ensure_go_toolchain() {
  local required installed
  required="$(required_go_version)"
  installed="$(installed_go_version || true)"
  printf 'Required Go version : %s\n' "$required"
  printf 'Installed Go version: %s\n' "${installed:-none}"
  if [[ -n "$installed" ]] && version_ge "$installed" "$required"; then return; fi
  confirm_exact "INSTALL-GO" \
    "The Go toolchain is missing or too old. The verified go.dev archive $required will replace /usr/local/go."
  install_official_go "$required"
}

build_bridge() {
  local release_dir="$RELEASE_ROOT/$BRIDGE_VERSION"
  patch_bind_host "$SOURCE_DIR"
  make -C "$SOURCE_DIR" build-nogui
  [[ -x "$SOURCE_DIR/bridge" ]] || die "The expected Bridge binary was not produced."
  "$SOURCE_DIR/bridge" --version
  install -d -o root -g root -m 0755 "$release_dir"
  install -o root -g root -m 0755 "$SOURCE_DIR/bridge" "$release_dir/bridge"
  ln -sfn "$release_dir/bridge" "$ACTIVE_LINK"
}
