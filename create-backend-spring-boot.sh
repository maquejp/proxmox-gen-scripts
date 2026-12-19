#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB_DIR="${SCRIPT_DIR}/lib"
TEMPLATES_DIR="${SCRIPT_DIR}/templates"

source "${LIB_DIR}/config.sh"
source "${LIB_DIR}/common.sh"
source "${LIB_DIR}/proxmox.sh"
source "${LIB_DIR}/ssh.sh"
source "${LIB_DIR}/shell.sh"
source "${LIB_DIR}/runtime-java.sh"
source "${LIB_DIR}/app-spring-boot.sh"
source "${LIB_DIR}/database.sh"
source "${LIB_DIR}/db-postgresql.sh"
source "${LIB_DIR}/db-mariadb.sh"
source "${LIB_DIR}/db-mongodb.sh"
source "${LIB_DIR}/git.sh"

# Defaults (interactive, no args)
NAME="spring-boot-dev"
VMID=""
IP=""
CORES="${DEFAULT_CORES}"
MEMORY="${DEFAULT_MEMORY}"
DISK="${DEFAULT_DISK}"
ROCKY_IMAGE="${ROCKY_IMAGE_DEFAULT}"

PROJECT_NAME="spring-boot-api"

DATABASE_ENGINE=""
DATABASE_VERSION=""
DB_NAME=""
DB_USER=""
DB_PASS=""
DB_HOST="127.0.0.1"
DB_PORT=""

echo "=== Create Spring Boot backend VM (Rocky Linux) ==="
echo

prompt_text NAME "VM name" "$NAME"
prompt_text VMID "VM ID"

DEFAULT_IP=""
if [[ "$VMID" =~ ^[0-9]+$ ]]; then
  DEFAULT_IP="192.168.88.${VMID}"
fi
prompt_text IP "Static IP" "$DEFAULT_IP"

prompt_text CORES "CPU cores" "$CORES"
prompt_text MEMORY "Memory" "$MEMORY"
prompt_text DISK "Disk size" "$DISK"

echo
prompt_text PROJECT_NAME "Spring Boot project name" "$PROJECT_NAME"

prompt_database_optional "$PROJECT_NAME"
if [[ -n "$DATABASE_ENGINE" ]]; then
  DB_PORT="$(database_port "$DATABASE_ENGINE")"
fi

INIT_GIT="y"
if confirm "Initialize Git repository?" "y"; then
  INIT_GIT="y"
  prompt_text GIT_USER_NAME "Git user name" "$GIT_USER_NAME"
  prompt_text GIT_USER_EMAIL "Git user email" "$GIT_USER_EMAIL"
else
  INIT_GIT="n"
fi

echo
log_info "Configuration summary:"
echo "  Name      : $NAME"
echo "  VM ID     : $VMID"
echo "  IP        : $IP"
echo "  Cores     : $CORES"
echo "  Memory    : $MEMORY"
echo "  Disk      : $DISK"
echo "  Storage   : $PROXMOX_STORAGE"
echo "  Bridge    : $PROXMOX_BRIDGE"
echo "  Image     : $ROCKY_IMAGE"
echo "  User      : $DEV_USER"
echo "  Project   : $PROJECT_NAME"
if [[ -n "$DATABASE_ENGINE" ]]; then
  echo "  Database  : ${DATABASE_ENGINE} ${DATABASE_VERSION} (local)"
  print_database_summary
else
  echo "  Database  : none"
fi
echo "  Init Git  : $INIT_GIT"
if [[ "$INIT_GIT" == "y" ]]; then
  echo "  Git user  : ${GIT_USER_NAME} <${GIT_USER_EMAIL}>"
fi
echo

confirm "Create this VM and scaffold Spring Boot?" "y" || { echo "Cancelled."; exit 0; }

provision_vm
wait_for_ssh "$IP"

VM_IP="$IP"
setup_dev_shell

install_java
install_maven

if [[ -n "$DATABASE_ENGINE" ]]; then
  case "$DATABASE_ENGINE" in
    postgresql)
      install_postgresql "$DATABASE_VERSION" "$PROJECT_NAME"
      ;;
    mariadb)
      install_mariadb "$DATABASE_VERSION" "$PROJECT_NAME"
      ;;
    mongodb)
      install_mongodb "$DATABASE_VERSION" "$PROJECT_NAME"
      ;;
    *)
      error "Unsupported database engine: ${DATABASE_ENGINE}"
      ;;
  esac
fi

create_spring_boot_project "$PROJECT_NAME"

if [[ "$INIT_GIT" == "y" ]]; then
  initialize_git_repo "$PROJECT_NAME" "$GIT_USER_NAME" "$GIT_USER_EMAIL"
fi

PROJECT_DIR="/home/${DEV_USER}/${PROJECT_NAME}"

echo
log_success "Spring Boot development VM ready:"
echo "  VM ID    : $VMID"
echo "  Name     : $NAME"
echo "  IP       : $IP"
echo "  User     : $DEV_USER"
echo "  SSH      : ssh -i ${SSH_PRIVATE_KEY_ADMIN} ${DEV_USER}@${IP}"
echo "  Project  : ${PROJECT_DIR}"
echo "  Service  : ${PROJECT_NAME}.service"
echo "  URL      : http://${IP}:8080"
echo "  Health   : http://${IP}:8080/health"
if [[ -n "$DATABASE_ENGINE" ]]; then
  echo
  log_info "Local ${DATABASE_ENGINE} database:"
  echo "  Host      : 127.0.0.1"
  echo "  Port      : ${DB_PORT}"
  print_database_summary
fi
echo
log_info "Next steps:"
echo "  ssh -i ${SSH_PRIVATE_KEY_ADMIN} ${DEV_USER}@${IP}"
echo "  cd ${PROJECT_DIR}"
if [[ -n "$DATABASE_ENGINE" ]]; then
  echo "  set -a && source .env && set +a"
fi
echo "  ./mvnw spring-boot:run"
echo "  sudo systemctl status ${PROJECT_NAME}.service"
