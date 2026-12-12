#!/usr/bin/env bash

# ==============================================================================
# Node.js runtime
# ==============================================================================

NODE_MAJOR_VERSION="${NODE_MAJOR_VERSION:-24}"

install_node() {
  if run_remote command -v node >/dev/null 2>&1; then
    log_info "Node.js already installed: $(run_remote node --version)"
    return
  fi

  log_info "Installing Node.js ${NODE_MAJOR_VERSION}..."
  run_remote bash -s -- "$NODE_MAJOR_VERSION" <<'REMOTE'
set -euo pipefail
NODE_MAJOR_VERSION="$1"

curl -fsSL "https://rpm.nodesource.com/setup_${NODE_MAJOR_VERSION}.x" -o /tmp/nodesource_setup.sh
sudo bash /tmp/nodesource_setup.sh
rm -f /tmp/nodesource_setup.sh
sudo dnf install -y nodejs
REMOTE

  log_success "Node.js installed: $(run_remote node --version) / npm $(run_remote npm --version)"
}
