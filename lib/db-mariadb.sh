#!/usr/bin/env bash

# ==============================================================================
# MariaDB installation and database setup
# ==============================================================================

install_mariadb() {
  local version="$1"
  local database_name="$2"

  if ! run_remote command -v mariadb >/dev/null 2>&1; then
    log_info "Installing MariaDB ${version}..."
    run_remote bash -s -- "$version" <<'REMOTE'
set -euo pipefail
VERSION="$1"

sudo tee /etc/yum.repos.d/mariadb.repo > /dev/null <<EOF
# MariaDB foundation repository
[mariadb]
name = MariaDB
baseurl = https://dlm.mariadb.com/repo/mariadb-server/${VERSION}/yum/rhel/10/x86_64
gpgkey = https://supplychain.mariadb.com/MariaDB-Server-GPG-KEY
gpgcheck = 1
enabled = 1
EOF

sudo dnf clean all
sudo dnf install -y MariaDB-server MariaDB-client
REMOTE
  else
    log_info "MariaDB is already installed."
  fi

  set_database_credentials "$database_name"

  log_info "Configuring MariaDB database '${DB_NAME}'..."
  run_remote bash -s -- "$DB_NAME" "$DB_USER" "$DB_PASS" <<'REMOTE'
set -euo pipefail
DB_NAME="$1"
DB_USER="$2"
DB_PASS="$3"

if [ -f /etc/my.cnf.d/mariadb-server.cnf ]; then
  sudo sed -i 's/^bind-address\s*=.*/bind-address = 0.0.0.0/' /etc/my.cnf.d/mariadb-server.cnf || true
fi

sudo systemctl enable mariadb
sudo systemctl restart mariadb

sudo mariadb -e "CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\`;"
sudo mariadb -e "CREATE USER IF NOT EXISTS '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';"
sudo mariadb -e "CREATE USER IF NOT EXISTS '${DB_USER}'@'%' IDENTIFIED BY '${DB_PASS}';"
sudo mariadb -e "GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${DB_USER}'@'localhost';"
sudo mariadb -e "GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${DB_USER}'@'%';"
sudo mariadb -e "FLUSH PRIVILEGES;"

if sudo systemctl is-active --quiet firewalld; then
  sudo firewall-cmd --add-port=3306/tcp --permanent >/dev/null 2>&1 || true
  sudo firewall-cmd --reload >/dev/null 2>&1 || true
fi
REMOTE

  log_success "MariaDB setup complete."
}
