#!/usr/bin/env bash

# ==============================================================================
# PostgreSQL installation and database setup
# ==============================================================================

install_postgresql() {
  local version="$1"
  local database_name="$2"
  local psql_bin="/usr/pgsql-${version}/bin/psql"

  if ! run_remote test -x "$psql_bin" >/dev/null 2>&1; then
    log_info "Installing PostgreSQL ${version}..."
    run_remote bash -s -- "$version" <<'REMOTE'
set -euo pipefail
VERSION="$1"

sudo dnf -qy module disable postgresql || true

sudo dnf install -y "https://download.postgresql.org/pub/repos/yum/reporpms/EL-10-x86_64/pgdg-redhat-repo-latest.noarch.rpm"
sudo dnf install -y \
  "postgresql${VERSION}-server" \
  "postgresql${VERSION}-contrib"

if [ ! -f "/var/lib/pgsql/${VERSION}/data/PG_VERSION" ]; then
  echo "Initializing PostgreSQL ${VERSION} database..."
  sudo "/usr/pgsql-${VERSION}/bin/postgresql-${VERSION}-setup" initdb
fi

PG_HBA="/var/lib/pgsql/${VERSION}/data/pg_hba.conf"
PG_CONF="/var/lib/pgsql/${VERSION}/data/postgresql.conf"

sudo sed -i '/^local\s\+all\s\+all\s\+peer/i local   all             postgres                                peer' "$PG_HBA"
sudo sed -i 's/^local\s\+all\s\+all\s\+peer/local   all             all                                     md5/' "$PG_HBA"
sudo sed -i 's/^host\s\+all\s\+all\s\+127.0.0.1\/32\s\+ident/host    all             all             127.0.0.1\/32            md5/' "$PG_HBA"
sudo sed -i 's/^host\s\+all\s\+all\s\+::1\/128\s\+ident/host    all             all             ::1\/128                 md5/' "$PG_HBA"

sudo sed -i "s/#listen_addresses = 'localhost'/listen_addresses = '*'/" "$PG_CONF"
echo "host    all             all             0.0.0.0/0               md5" | sudo tee -a "$PG_HBA" >/dev/null

if sudo systemctl is-active --quiet firewalld; then
  sudo firewall-cmd --add-port=5432/tcp --permanent >/dev/null 2>&1 || true
  sudo firewall-cmd --reload >/dev/null 2>&1 || true
fi

sudo systemctl daemon-reload
sudo systemctl enable "postgresql-${VERSION}"
sudo systemctl restart "postgresql-${VERSION}"
REMOTE
  else
    log_info "PostgreSQL ${version} is already installed."
    run_remote bash -s -- "$version" <<'REMOTE'
set -euo pipefail
sudo systemctl enable --now "postgresql-$1"
REMOTE
  fi

  set_database_credentials "$database_name"

  log_info "Configuring PostgreSQL database '${DB_NAME}'..."
  run_remote bash -s -- "$version" "$DB_NAME" "$DB_USER" "$DB_PASS" <<'REMOTE'
set -euo pipefail
VERSION="$1"
DB_NAME="$2"
DB_USER="$3"
DB_PASS="$4"

PSQL="/usr/pgsql-${VERSION}/bin/psql"

sudo -u postgres "$PSQL" -tAc "SELECT 1 FROM pg_roles WHERE rolname='$DB_USER'" | grep -q 1 || \
  sudo -u postgres "$PSQL" -c "CREATE USER $DB_USER WITH PASSWORD '$DB_PASS' CREATEDB;"

sudo -u postgres "$PSQL" -lqt | cut -d \| -f 1 | grep -qw "$DB_NAME" || \
  sudo -u postgres "$PSQL" -c "CREATE DATABASE $DB_NAME OWNER $DB_USER;"
REMOTE

  log_success "PostgreSQL setup complete."
}
