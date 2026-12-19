# Internals

This document explains how the scripts are organised and how to extend them.
The goal is a small set of boring, reusable libraries with thin context wrappers.

## Repository layout

```text
.
├── create-vm.sh                    # base VM only
├── create-frontend-angular.sh
├── create-frontend-react.sh
├── create-backend-express.sh
├── create-backend-laravel.sh
├── create-backend-spring-boot.sh
├── create-db-postgresql.sh
├── create-db-mariadb.sh
├── create-db-mongodb.sh
├── delete-vm.sh
├── lib/
│   ├── config.sh                   # shared constants / defaults
│   ├── common.sh                   # logging, prompts, cleanup traps
│   ├── proxmox.sh                  # validation + qm provisioning
│   ├── ssh.sh                      # SSH wait + remote execution
│   ├── shell.sh                    # developer shell bootstrap
│   ├── runtime-node.sh             # Node.js
│   ├── runtime-php.sh              # PHP + Composer
│   ├── runtime-java.sh             # Java + Maven
│   ├── app-angular.sh              # Angular scaffold
│   ├── app-react.sh                # Vite + React scaffold
│   ├── app-express.sh              # Express + TypeScript scaffold
│   ├── app-laravel.sh              # Laravel scaffold
│   ├── app-spring-boot.sh          # Spring Boot scaffold
│   ├── database.sh                 # database prompts + credentials
│   ├── db-postgresql.sh            # PostgreSQL installer
│   ├── db-mariadb.sh               # MariaDB installer
│   ├── db-mongodb.sh               # MongoDB installer
│   └── git.sh                      # local Git initialization
├── templates/
│   └── aliases                     # Bash aliases copied into every VM
└── docs/
    ├── contexts.md
    ├── internals.md
    └── troubleshooting.md
```

## Layering

```text
create-*.sh            orchestration: defaults, prompts, summary, call sequence
    │
    ├── lib/runtime-*.sh   language runtime installation
    ├── lib/app-*.sh       project scaffolding + systemd unit
    ├── lib/db-*.sh        database installation + database/user creation
    │
    ├── lib/proxmox.sh     VM lifecycle (qm)
    ├── lib/ssh.sh         SSH readiness + remote command execution
    ├── lib/shell.sh       base developer environment
    ├── lib/git.sh         local repository initialization
    │
    └── lib/config.sh + lib/common.sh   constants, logging, prompts
```

Context scripts are the only place that knows the order of operations. Libraries
never source each other; the wrapper sources what it needs. This keeps each file
testable and avoids circular dependencies.

## Library contract

Scripts communicate through global variables — the same style used throughout
the project.

| Variable | Set by | Meaning |
|---|---|---|
| `NAME` | wrapper prompt | Proxmox VM name |
| `VMID` | wrapper prompt | Proxmox VM ID |
| `IP` | wrapper prompt | Requested static IP |
| `VM_IP` | wrapper after SSH wait | IP used by `run_remote` |
| `CORES`, `MEMORY`, `DISK` | wrapper prompts | VM resources |
| `ROCKY_IMAGE` | wrapper | qcow2 path |
| `DEV_USER` | `config.sh` | Linux user (`dev`) |
| `PROJECT_NAME` | wrapper prompt | Scaffold directory name |
| `DATABASE_ENGINE`, `DATABASE_VERSION` | DB prompts | `postgresql`, `mariadb`, `mongodb` |
| `DB_NAME`, `DB_USER`, `DB_PASS` | `set_database_credentials` | Derived credentials |
| `DB_HOST`, `DB_PORT` | wrapper / `database_port` | Connection target (`127.0.0.1` + engine port) |

### `lib/config.sh`

Constants only: user, protected VMIDs, Proxmox storage/network/machine settings,
resource defaults, SSH key paths and timeout, Rocky image path/URL, eza version,
Git defaults.

### `lib/common.sh`

- `log_info`, `log_success`, `log_warn`, `log_error`, `error`
- `confirm <prompt> <default>` — `Y/n` or `y/N`, defaults on non-TTY
- `prompt_text <var> <prompt> [default]` — re-prompts until non-empty if no default
- `prompt_choice <var> <prompt> <max> [default]` — numeric menu, defaults on non-TTY
- `add_cleanup`, `run_cleanups` — the `EXIT/INT/TERM` trap

Non-TTY behaviour exists so functions can be exercised in tests, but the scripts
are designed for manual execution.

### `lib/proxmox.sh`

Validation and provisioning:

- `validate_vmid`, `validate_vmid_available`, `validate_ip`,
  `validate_ip_not_configured`, `validate_cores`, `validate_disk`
- `memory_to_mib` — accepts `16G`, `16GiB`, `16384`, `16384M`
- `download_rocky_image`, `validate_rocky_image`
- `validate_ssh_admin_key`
- `create_vm`, `configure_disk`, `configure_cloud_init`, `start_vm`
- `provision_vm` — runs all validations, then create → import → resize →
  Cloud-Init → start

`create_vm` uses `q35`, SeaBIOS, `host` CPU, virtio networking on the configured
bridge, `firewall=1` on the NIC, `l26` OS type and the QEMU guest agent.
`configure_disk` imports the image, uses `virtio-scsi-single`, adds
`iothread=1`, resizes `scsi0`, and sets the boot order. `configure_cloud_init`
adds a Cloud-Init drive, sets `ciuser`, injects the admin public key and applies
`ip=<IP>/24,gw=<gateway>`.

### `lib/ssh.sh`

- `get_vm_ip` — reads `ipconfig0` from `qm config` (for reusing an existing VM)
- `remove_stale_ssh_host_key` — prevents host-key prompts after VM rebuilds
- `wait_for_ssh <ip>` — `BatchMode`, `IdentitiesOnly`, `accept-new`, 3 s connect
  timeout, retries every 2 s for `SSH_TIMEOUT` seconds (default 180)
- `run_remote <cmd...>` — SSH as `dev@$VM_IP` with the admin key

All remote work goes through `run_remote`. Remote scripts are sent on stdin with
`run_remote bash -s -- <args>` so local variables cannot leak accidentally.

### `lib/shell.sh`

`setup_dev_shell` runs once per VM:

1. `dnf upgrade --refresh -y` with up to 10 retries (5 s apart) for lock/cache races.
2. Enables CRB and installs EPEL if missing (also retried).
3. Installs missing `git`, `bat`, `ripgrep`.
4. Installs eza from its GitHub release into `~/.local/bin`.
5. Installs Starship into `~/.local/bin`.
6. Ensures `~/.local/bin` is on `PATH` in `.bashrc`.
7. Sets `TERM=xterm-256color`.
8. Writes `templates/aliases` to `~/.config/bash/aliases` and sources it from
   `.bashrc`.
9. Writes `~/.config/starship.toml` and initializes Starship.

Aliases are base64-encoded on the Proxmox host and decoded inside the VM, which
avoids quoting/here-doc issues over SSH.

### `lib/runtime-*.sh`

- `runtime-node.sh` — Node.js 24 via NodeSource, skips if `node` exists.
  `NODE_MAJOR_VERSION` can be overridden in the environment.
- `runtime-php.sh` — PHP `8.4` from Remi (module reset + `php:remi-8.4`),
  required extensions, then Composer with checksum verification.
- `runtime-java.sh` — `java-25-openjdk-devel`, then Maven from AppStream and
  Java 25 alternatives. Maven is installed system-wide because the systemd unit
  must not execute `mvnw` from `/home` (SELinux `init_t` cannot execute
  `user_home_t`; see [troubleshooting](troubleshooting.md#systemd-service-fails-with-203exec)).

### `lib/app-*.sh`

Each `create_<context>_project <project_name>` function:

- refuses to continue if `/home/dev/<project>` exists (except frontends, whose
  generators handle a new directory themselves),
- creates the project as `dev`,
- writes a systemd unit for backends and starts it.

Backends receive the database connection as positional arguments
(`DATABASE_ENGINE`, `DB_NAME`, `DB_USER`, `DB_PASS`, `DB_HOST`, `DB_PORT`) and
emit a `GET /health` route. Frontend generators intentionally leave dependency
installation to you.

### Database wiring

With a local database selected, the wrapper provisions it **before** calling the
scaffold, so the service starts with a reachable database:

- Express installs only the selected driver, writes `.env` (mode `600`) and
  reads it with `process.loadEnvFile()`.
- Laravel writes the connection to `.env` and, for PostgreSQL/MariaDB, runs
  `php artisan migrate`. Its `/health` uses PDO for SQL and the
  `mongodb` PHP extension for MongoDB. Laravel keeps SQLite for its own
  session/cache tables, so a MongoDB selection is health-check only.
- Spring Boot asks start.spring.io for engine-specific dependencies, writes
  `.env`, references the variables from `application.properties`, and loads
  them through the systemd unit's `EnvironmentFile`.

`/health` always answers HTTP `200` with `status: ok|degraded` and a `database`
object (`engine`, `status: live|down|not_configured`, `host`, `port`,
`database`, `version`, `latencyMs`, `error` when down). The password is never
included. Each request performs a live ping; nothing is cached.

### `lib/database.sh` and `lib/db-*.sh`

`database.sh` owns naming and prompts:

```text
slug   = lowercase(name), '-' -> '_', non [a-z0-9_] -> '_'
DB     = slug
USER   = slug + "_user"
PASS   = slug + "_secret"
```

`prompt_database_optional <project>` is the shared backend flow; it sets
`DATABASE_ENGINE`/`DATABASE_VERSION`, and the wrapper derives `DB_PORT` with
`database_port <engine>` (5432, 3306 or 27017). `DB_HOST` defaults to
`127.0.0.1`. Each `install_<engine> <version> <database_name>`:

1. installs the engine if absent (idempotent check),
2. calls `set_database_credentials`,
3. creates the database and user over SSH (MongoDB first pings `mongod` for up
   to 30 s so it does not race service startup),
4. opens the engine port when `firewalld` is active.

### `lib/git.sh`

`initialize_git_repo <project> [name] [email]` runs `git init -b main`,
configures the local identity, adds everything and commits
`chore: initialize project`. No remote is configured.

## Adding a new context

1. Add a runtime library if the stack needs a new language:
   `lib/runtime-<lang>.sh` exposing `install_<lang>`.
2. Add a scaffold library: `lib/app-<name>.sh` exposing
   `create_<name>_project <project_name>`.
3. Create a thin wrapper modeled on an existing one:

```bash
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
source "${LIB_DIR}/runtime-<lang>.sh"
source "${LIB_DIR}/app-<name>.sh"
source "${LIB_DIR}/database.sh"      # backends only
source "${LIB_DIR}/db-postgresql.sh" # backends only
source "${LIB_DIR}/db-mariadb.sh"
source "${LIB_DIR}/db-mongodb.sh"
source "${LIB_DIR}/git.sh"

NAME="<name>-dev"
VMID=""
IP=""
CORES="${DEFAULT_CORES}"
MEMORY="${DEFAULT_MEMORY}"
DISK="${DEFAULT_DISK}"
ROCKY_IMAGE="${ROCKY_IMAGE_DEFAULT}"
PROJECT_NAME="<name>-app"
DB_HOST="127.0.0.1"
DB_PORT=""

# prompts, optional database, optional Git, summary, confirmation...
# backend wrappers set DB_PORT="$(database_port "$DATABASE_ENGINE")" when a DB is chosen

provision_vm
wait_for_ssh "$IP"
VM_IP="$IP"
setup_dev_shell
install_<lang>

# backends: install the chosen database before scaffolding
install_<engine> "$DATABASE_VERSION" "$PROJECT_NAME"

create_<name>_project "$PROJECT_NAME"

# optional Git, final summary
```

4. Make it executable (`chmod +x`) and run `bash -n` on every touched file.
5. Test on Proxmox: create, connect, exercise the service/port, then delete.

### Adding a database engine

1. Add `prompt_<engine>_version` to `lib/database.sh`.
2. Add `lib/db-<engine>.sh` with
   `install_<engine> <version> <database_name>` following the existing pattern
   (idempotent install, `set_database_credentials`, create DB/user, firewall).
3. Add a numbered engine option to `prompt_database_optional` and a `case`
   branch in each backend wrapper.
4. Add `create-db-<engine>.sh` as a thin standalone wrapper and a source line in
   every backend that should support it.

## Conventions

- Script and file names are hyphenated: `create-backend-spring-boot.sh`,
  `lib/runtime-php.sh`, `lib/db-postgresql.sh`.
- One context per executable script; no CLI flags; prompts only.
- Do not hide destructive work: deletion stays in `delete-vm.sh`.
- Prefer idempotent checks (`command -v`, file tests, service enable) inside
  libraries; keep wrappers declarative.
- Keep all versions local to their runtime/scaffold file or prompt, not scattered.
- Quote paths and remote heredocs carefully: outer heredocs are quoted
  (`<<'REMOTE'`) so expansions happen in the VM; inner unit-file heredocs are
  unquoted so remote variables expand.
- Run `bash -n` on changed shell files before committing. `shellcheck` is optional
  (not installed by default on the Proxmox host).
