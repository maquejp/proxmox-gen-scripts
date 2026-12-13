#!/usr/bin/env bash

# ==============================================================================
# Database helpers and prompts
# ==============================================================================

db_identifier() {
  local value="$1"
  value="${value//-/_}"
  value="${value//[^a-zA-Z0-9_]/_}"
  printf '%s' "${value,,}"
}

database_port() {
  case "$1" in
    postgresql) echo "5432" ;;
    mariadb) echo "3306" ;;
    mongodb) echo "27017" ;;
    *) echo "" ;;
  esac
}

set_database_credentials() {
  local database_name="$1"
  local slug
  slug="$(db_identifier "$database_name")"

  DB_NAME="$slug"
  DB_USER="${slug}_user"
  DB_PASS="${slug}_secret"
}

prompt_postgresql_version() {
  local choice

  echo
  echo "PostgreSQL version:"
  echo "  1) PostgreSQL 17 (Latest)"
  echo "  2) PostgreSQL 16"
  echo "  3) PostgreSQL 15"
  prompt_choice choice "Choice" 3 1

  case "$choice" in
    1) DATABASE_VERSION="17" ;;
    2) DATABASE_VERSION="16" ;;
    3) DATABASE_VERSION="15" ;;
  esac
}

prompt_mariadb_version() {
  local choice

  echo
  echo "MariaDB version:"
  echo "  1) MariaDB 11.4 (LTS)"
  echo "  2) MariaDB 10.11 (LTS)"
  prompt_choice choice "Choice" 2 1

  case "$choice" in
    1) DATABASE_VERSION="11.4" ;;
    2) DATABASE_VERSION="10.11" ;;
  esac
}

prompt_mongodb_version() {
  local choice

  echo
  echo "MongoDB version:"
  echo "  1) MongoDB 8.0 (Latest)"
  echo "  2) MongoDB 7.0"
  prompt_choice choice "Choice" 2 1

  case "$choice" in
    1) DATABASE_VERSION="8.0" ;;
    2) DATABASE_VERSION="7.0" ;;
  esac
}

print_database_summary() {
  echo "  DB name   : $DB_NAME"
  echo "  DB user   : $DB_USER"
  echo "  DB pass   : $DB_PASS"
}

prompt_database_optional() {
  local project_name="$1"
  local choice

  DATABASE_ENGINE=""
  DATABASE_VERSION=""
  DB_NAME=""
  DB_USER=""
  DB_PASS=""

  confirm "Provision a local database for this backend?" "n" || return 0

  echo
  echo "Database engine:"
  echo "  1) PostgreSQL"
  echo "  2) MariaDB"
  echo "  3) MongoDB"
  prompt_choice choice "Choice" 3 1

  case "$choice" in
    1)
      DATABASE_ENGINE="postgresql"
      prompt_postgresql_version
      ;;
    2)
      DATABASE_ENGINE="mariadb"
      prompt_mariadb_version
      ;;
    3)
      DATABASE_ENGINE="mongodb"
      prompt_mongodb_version
      ;;
  esac

  set_database_credentials "$project_name"
}
