#!/usr/bin/env bash

# ==============================================================================
# MongoDB installation and database setup
# ==============================================================================

install_mongodb() {
  local version="$1"
  local database_name="$2"

  if ! run_remote command -v mongod >/dev/null 2>&1; then
    log_info "Installing MongoDB ${version}..."
    run_remote bash -s -- "$version" <<'REMOTE'
set -euo pipefail
VERSION="$1"

sudo tee /etc/yum.repos.d/mongodb-org.repo > /dev/null <<EOF
[mongodb-org]
name=MongoDB Repository
baseurl=https://repo.mongodb.org/yum/redhat/9/mongodb-org/${VERSION}/x86_64/
gpgcheck=1
enabled=1
gpgkey=https://pgp.mongodb.com/server-${VERSION}.asc
EOF

sudo dnf clean all
sudo dnf install -y mongodb-org
REMOTE
  else
    log_info "MongoDB is already installed."
  fi

  set_database_credentials "$database_name"

  log_info "Configuring MongoDB database '${DB_NAME}'..."
  run_remote bash -s -- "$DB_NAME" "$DB_USER" "$DB_PASS" <<'REMOTE'
set -euo pipefail
DB_NAME="$1"
DB_USER="$2"
DB_PASS="$3"

if [ -f /etc/mongod.conf ]; then
  sudo sed -i 's/bindIp: 127.0.0.1/bindIp: 0.0.0.0/' /etc/mongod.conf
fi

sudo systemctl enable mongod
sudo systemctl restart mongod

MONGO_SHELL=""
if command -v mongosh >/dev/null 2>&1; then
  MONGO_SHELL="mongosh"
elif command -v mongo >/dev/null 2>&1; then
  MONGO_SHELL="mongo"
fi

if [ -z "$MONGO_SHELL" ]; then
  echo "MongoDB shell not found (mongosh/mongo)." >&2
  exit 1
fi

ready=0
for _ in $(seq 1 30); do
  if "$MONGO_SHELL" --quiet --eval 'db.runCommand({ping:1}).ok' admin >/dev/null 2>&1; then
    ready=1
    break
  fi
  sleep 1
done

if [ "$ready" -ne 1 ]; then
  echo "MongoDB did not become ready within 30 seconds." >&2
  exit 1
fi

"$MONGO_SHELL" "$DB_NAME" --eval "
  db.createUser({
    user: '$DB_USER',
    pwd: '$DB_PASS',
    roles: [{ role: 'dbOwner', db: '$DB_NAME' }]
  })
" || echo "MongoDB user may already exist."

if sudo systemctl is-active --quiet firewalld; then
  sudo firewall-cmd --add-port=27017/tcp --permanent >/dev/null 2>&1 || true
  sudo firewall-cmd --reload >/dev/null 2>&1 || true
fi
REMOTE

  log_success "MongoDB setup complete."
}
