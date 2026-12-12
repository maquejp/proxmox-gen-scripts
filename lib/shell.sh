#!/usr/bin/env bash

# ==============================================================================
# Developer shell environment setup
# ==============================================================================

install_system_packages() {
  log_info "Updating Rocky Linux packages..."
  run_remote bash -s <<'REMOTE'
set -euo pipefail
for i in {1..10}; do
  if sudo dnf upgrade --refresh -y; then
    break
  fi
  if [ "$i" -eq 10 ]; then
    echo "Failed to run dnf upgrade after 10 attempts." >&2
    exit 1
  fi
  echo "DNF command failed (possibly locked), retrying in 5 seconds... (attempt $i/10)" >&2
  sleep 5
done
REMOTE

  log_info "Configuring Rocky Linux repositories..."
  run_remote bash -s <<'REMOTE'
set -euo pipefail
sudo dnf config-manager --enable crb
if ! rpm -q epel-release >/dev/null 2>&1; then
  for i in {1..10}; do
    if sudo dnf install -y epel-release; then
      break
    fi
    if [ "$i" -eq 10 ]; then
      echo "Failed to install epel-release after 10 attempts." >&2
      exit 1
    fi
    echo "DNF command failed, retrying in 5 seconds... (attempt $i/10)" >&2
    sleep 5
  done
fi
REMOTE

  log_info "Installing shell packages..."
  run_remote bash -s <<'REMOTE'
set -euo pipefail
packages=()
command -v git >/dev/null 2>&1 || packages+=(git)
command -v bat >/dev/null 2>&1 || packages+=(bat)
command -v rg  >/dev/null 2>&1 || packages+=(ripgrep)
if [[ ${#packages[@]} -gt 0 ]]; then
  for i in {1..10}; do
    if sudo dnf install -y "${packages[@]}"; then
      break
    fi
    if [ "$i" -eq 10 ]; then
      echo "Failed to install packages after 10 attempts." >&2
      exit 1
    fi
    echo "DNF command failed, retrying in 5 seconds... (attempt $i/10)" >&2
    sleep 5
  done
else
  echo "git, bat and ripgrep already installed."
fi
REMOTE
}

install_eza() {
  log_info "Installing eza..."
  run_remote bash -s -- "${EZA_VERSION}" <<'REMOTE'
set -euo pipefail
EZA_VERSION="$1"
BIN_DIR="$HOME/.local/bin"
mkdir -p "$BIN_DIR"
if [[ -x "$BIN_DIR/eza" ]] && "$BIN_DIR/eza" --version | grep -q "v${EZA_VERSION}"; then
  echo "eza v${EZA_VERSION} already installed."
  exit 0
fi
tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT
curl -fsSL --retry 3 --retry-delay 2 \
  "https://github.com/eza-community/eza/releases/download/v${EZA_VERSION}/eza_x86_64-unknown-linux-gnu.tar.gz" \
  -o "$tmp_dir/eza.tar.gz"
tar -xzf "$tmp_dir/eza.tar.gz" -C "$tmp_dir"
install -m 0755 "$tmp_dir/eza" "$BIN_DIR/eza"
"$BIN_DIR/eza" --version | head -1
REMOTE
}

install_starship() {
  log_info "Installing Starship..."
  run_remote bash -s <<'REMOTE'
set -euo pipefail
BIN_DIR="$HOME/.local/bin"
mkdir -p "$BIN_DIR"
if [[ -x "$BIN_DIR/starship" ]]; then
  "$BIN_DIR/starship" --version | head -1
  exit 0
fi
curl -fsSL --retry 3 --retry-delay 2 https://starship.rs/install.sh | sh -s -- -y -b "$BIN_DIR"
"$BIN_DIR/starship" --version | head -1
REMOTE
}

configure_path() {
  log_info "Configuring PATH..."
  run_remote bash -s <<'REMOTE'
set -euo pipefail
BASHRC="$HOME/.bashrc"
python3 - "$BASHRC" <<'PY'
from pathlib import Path
import sys

bashrc = Path(sys.argv[1])
content = bashrc.read_text() if bashrc.exists() else ""
marker = "# Local user binaries"
block = """# Local user binaries

if [[ -d "$HOME/.local/bin" ]]; then
    case ":$PATH:" in
        *":$HOME/.local/bin:"*) ;;
        *) export PATH="$HOME/.local/bin:$PATH" ;;
    esac
fi
"""
aliases_marker = "# Load development aliases"
if marker in content:
    before, rest = content.split(marker, 1)
    if aliases_marker in rest:
        suffix = rest[rest.index(aliases_marker):]
        bashrc.write_text(before + block + "\n" + suffix)
    else:
        bashrc.write_text(before + block + "\n")
else:
    bashrc.write_text(content.rstrip() + "\n\n" + block)
PY
REMOTE
}

configure_term() {
  log_info "Configuring TERM environment variable..."
  run_remote bash -s <<'REMOTE'
set -euo pipefail
BASHRC="$HOME/.bashrc"
touch "$BASHRC"
if ! grep -Fq 'export TERM=xterm-256color' "$BASHRC"; then
  cat >> "$BASHRC" <<'EOF'

# Set terminal type for compatibility
export TERM=xterm-256color
EOF
fi
REMOTE
}

configure_aliases() {
  log_info "Configuring Bash aliases..."
  [[ -f "${TEMPLATES_DIR}/aliases" ]] || error "Alias template not found: ${TEMPLATES_DIR}/aliases"

  local encoded
  encoded=$(base64 < "${TEMPLATES_DIR}/aliases" | tr -d '\n')

  run_remote bash -s -- "$encoded" <<'REMOTE'
set -euo pipefail
ENCODED="$1"
CONFIG_DIR="$HOME/.config/bash"
ALIASES_FILE="$CONFIG_DIR/aliases"
BASHRC="$HOME/.bashrc"
mkdir -p "$CONFIG_DIR"
echo "$ENCODED" | base64 -d > "$ALIASES_FILE"
touch "$BASHRC"
if ! grep -Fq '# Load development aliases' "$BASHRC"; then
  cat >> "$BASHRC" <<'EOF'

# Load development aliases
if [[ -f "$HOME/.config/bash/aliases" ]]; then
  source "$HOME/.config/bash/aliases"
fi
EOF
fi
REMOTE
}

configure_starship() {
  log_info "Configuring Starship..."
  run_remote bash -s <<'REMOTE'
set -euo pipefail
CONFIG_DIR="$HOME/.config"
STARSHIP_CONFIG="$CONFIG_DIR/starship.toml"
BASHRC="$HOME/.bashrc"
mkdir -p "$CONFIG_DIR"
cat > "$STARSHIP_CONFIG" <<'EOF'
"$schema" = 'https://starship.rs/config-schema.json'
add_newline = false
[username]
show_always = true
[hostname]
ssh_only = true
[directory]
truncation_length = 3
[git_branch]
symbol = 'git:'
EOF
touch "$BASHRC"
if ! grep -Fq '# Initialize Starship' "$BASHRC"; then
  cat >> "$BASHRC" <<'EOF'

# Initialize Starship
if command -v starship >/dev/null 2>&1; then
  eval "$(starship init bash)"
fi
EOF
fi
REMOTE
}

setup_dev_shell() {
  echo
  log_info "Configuring developer shell on ${DEV_USER}@${VM_IP}..."
  install_system_packages
  install_eza
  install_starship
  configure_path
  configure_term
  configure_aliases
  configure_starship
  log_success "Developer shell setup complete."
}
