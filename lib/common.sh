#!/usr/bin/env bash

# ==============================================================================
# Common utilities and logging
# ==============================================================================

# Color codes (if terminal supports)
if [[ -t 1 ]]; then
  COLOR_RESET="\033[0m"
  COLOR_RED="\033[0;31m"
  COLOR_YELLOW="\033[0;33m"
  COLOR_GREEN="\033[0;32m"
  COLOR_CYAN="\033[0;36m"
else
  COLOR_RESET=""
  COLOR_RED=""
  COLOR_YELLOW=""
  COLOR_GREEN=""
  COLOR_CYAN=""
fi

log_info() {
  echo -e "${COLOR_CYAN}ℹ ${COLOR_RESET}$*"
}

log_success() {
  echo -e "${COLOR_GREEN}✓ ${COLOR_RESET}$*"
}

log_warn() {
  echo -e "${COLOR_YELLOW}⚠ ${COLOR_RESET}$*"
}

log_error() {
  echo -e "${COLOR_RED}✗ ${COLOR_RESET}$*" >&2
}

error() {
  log_error "$*"
  exit 1
}