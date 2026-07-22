#!/usr/bin/env bash

detect_distro() {
  DISTRO_ID="unknown"
  DISTRO_LIKE=""
  DISTRO_NAME="Linux"

  if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    source /etc/os-release
    DISTRO_ID="${ID:-unknown}"
    DISTRO_LIKE="${ID_LIKE:-}"
    DISTRO_NAME="${PRETTY_NAME:-${NAME:-Linux}}"
  fi

  case "$DISTRO_ID" in
    debian|ubuntu|linuxmint|pop) DISTRO_FAMILY="debian" ;;
    fedora|rhel|centos|rocky|almalinux) DISTRO_FAMILY="fedora" ;;
    *)
      if [[ " $DISTRO_LIKE " == *" debian "* ]]; then
        DISTRO_FAMILY="debian"
      elif [[ " $DISTRO_LIKE " == *" fedora "* || " $DISTRO_LIKE " == *" rhel "* ]]; then
        DISTRO_FAMILY="fedora"
      else
        die "Unsupported distribution: $DISTRO_NAME"
      fi
      ;;
  esac
}

install_dependencies() {
  local packages
  if [[ "$DISTRO_FAMILY" == debian ]]; then
    packages=(
      ca-certificates curl git make gcc g++ libc6-dev pkg-config
      libsecret-1-dev libglvnd-dev libfido2-dev libcbor-dev libssl-dev
      cmake ninja-build gnupg pass python3 zip unzip tar
    )
    apt-get update
    env DEBIAN_FRONTEND=noninteractive apt-get install -y "${packages[@]}"
  else
    packages=(
      ca-certificates curl git make gcc gcc-c++ glibc-devel pkgconf-pkg-config
      libsecret-devel libglvnd-devel libfido2-devel libcbor-devel openssl-devel
      cmake ninja-build gnupg2 pass python3 zip unzip tar findutils
    )
    dnf install -y "${packages[@]}"
  fi
}
