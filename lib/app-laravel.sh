#!/usr/bin/env bash

# ==============================================================================
# Laravel application scaffold
# ==============================================================================

create_laravel_project() {
  local project_name="$1"

  if run_remote test -e "/home/${DEV_USER}/${project_name}"; then
    error "Project directory already exists on VM: /home/${DEV_USER}/${project_name}"
  fi

  log_info "Creating Laravel project '${project_name}'..."
  run_remote bash -s -- "$project_name" "$DEV_USER" <<'REMOTE'
set -euo pipefail
PROJECT_NAME="$1"
DEV_USER="$2"
PROJECT_DIR="/home/${DEV_USER}/${PROJECT_NAME}"

cd "/home/${DEV_USER}"

composer create-project laravel/laravel "$PROJECT_NAME" --no-interaction --prefer-dist

cd "$PROJECT_DIR"

cat <<EOF | sudo tee "/etc/systemd/system/${PROJECT_NAME}.service" >/dev/null
[Unit]
Description=Laravel Backend API (${PROJECT_NAME})
After=network.target

[Service]
Type=simple
User=${DEV_USER}
WorkingDirectory=${PROJECT_DIR}
ExecStart=/usr/bin/php artisan serve --host=0.0.0.0 --port=8000
Restart=always
Environment=APP_ENV=local

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable "${PROJECT_NAME}.service"
sudo systemctl start "${PROJECT_NAME}.service"
REMOTE

  log_success "Laravel project created."
}
