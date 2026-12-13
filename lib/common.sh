#!/usr/bin/env bash

# ==============================================================================
# Common utilities and logging
# ==============================================================================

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

confirm() {
  local prompt="$1"
  local default="${2:-n}"
  local response
  local options

  if [[ "$default" =~ ^[Yy]$ ]]; then
    options="Y/n"
  else
    options="y/N"
  fi

  if [[ ! -t 0 ]]; then
    [[ "$default" =~ ^[Yy]$ ]]
    return
  fi

  while true; do
    read -r -p "${prompt} [${options}]: " response
    response="${response:-$default}"
    case "$response" in
      [Yy]*) return 0 ;;
      [Nn]*) return 1 ;;
      *) echo "Please answer yes/no." >&2 ;;
    esac
  done
}

prompt_choice() {
  local var_name="$1"
  local prompt="$2"
  local max="$3"
  local default="${4:-1}"
  local response=""

  if ! [[ -t 0 ]]; then
    printf -v "$var_name" '%s' "$default"
    return
  fi

  while true; do
    read -r -p "$prompt [$default]: " response
    response="${response:-$default}"
    if [[ "$response" =~ ^[0-9]+$ ]] && (( response >= 1 && response <= max )); then
      printf -v "$var_name" '%s' "$response"
      return
    fi
    echo "Invalid choice. Enter a number between 1 and $max." >&2
  done
}

prompt_text() {
  local var_name="$1"
  local prompt="$2"
  local default="${3:-}"
  local current="${!var_name:-}"
  local response=""

  # Prefer explicit default; fall back to current value.
  if [[ -z "$default" && -n "$current" ]]; then
    default="$current"
  fi

  if ! [[ -t 0 ]]; then
    if [[ -n "$default" ]]; then
      printf -v "$var_name" '%s' "$default"
      return
    fi
    error "$var_name is required"
  fi

  if [[ -n "$default" ]]; then
    read -r -p "$prompt [$default]: " response
    response="${response:-$default}"
  else
    while [[ -z "$response" ]]; do
      read -r -p "$prompt: " response
      if [[ -z "$response" ]]; then
        echo "Value cannot be empty." >&2
      fi
    done
  fi

  printf -v "$var_name" '%s' "$response"
}

cleanup_traps=()
add_cleanup() {
  cleanup_traps+=("$1")
}

run_cleanups() {
  local i
  for ((i = ${#cleanup_traps[@]} - 1; i >= 0; i--)); do
    eval "${cleanup_traps[i]}" || true
  done
  cleanup_traps=()
}

trap 'run_cleanups' EXIT INT TERM
