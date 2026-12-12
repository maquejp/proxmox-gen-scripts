#!/usr/bin/env bash

# ==============================================================================
# Git initialization (remote)
# ==============================================================================

initialize_git_repo() {
  local project_name="$1"
  local git_user_name="${2:-dev}"
  local git_user_email="${3:-dev@localhost}"

  log_info "Initializing Git repository..."
  run_remote bash -s -- "$project_name" "$DEV_USER" "$git_user_name" "$git_user_email" <<'REMOTE'
set -euo pipefail
PROJECT_NAME="$1"
DEV_USER="$2"
GIT_USER_NAME="$3"
GIT_USER_EMAIL="$4"

PROJECT_DIR="/home/${DEV_USER}/${PROJECT_NAME}"
cd "$PROJECT_DIR"

git init -b main
git config user.name "$GIT_USER_NAME"
git config user.email "$GIT_USER_EMAIL"
git add .
git commit -m "chore: initialize project"
REMOTE
  log_success "Git repository initialized."
}
