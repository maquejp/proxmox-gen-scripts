# Proxmox Development Environment

Interactive, no-argument Bash scripts that provision isolated development VMs on a
Proxmox VE host. One script per context: it creates the VM, configures the base
developer shell, installs the runtime, scaffolds the project or database, and
prints the connection details.

Built for a personal/home lab. Everything is executed manually: there are no CLI
flags, no automation entrypoints and no hidden configuration files.

## Documentation map

| Document | Contents |
|---|---|
| **README.md** (this file) | Overview, requirements, quick start, defaults, access |
| [docs/contexts.md](docs/contexts.md) | Per-script reference: prompts, runtimes, ports, databases |
| [docs/internals.md](docs/internals.md) | Architecture, shared libraries, adding a new context |
| [docs/troubleshooting.md](docs/troubleshooting.md) | Known issues and fixes (SSH, DNF, SELinux, services) |

## Principles

- **Rocky Linux 10 by default** — use another OS only for a real technical need.
- **One context per script** — `create-<type>-<name>.sh`, fully interactive, no args.
- **End-to-end** — a context script provisions the VM _and_ sets up that context.
- **Thin wrappers, shared libraries** — DRY/SOLID/KISS; context scripts orchestrate.
- **Cloud-Init + SSH keys** — no SSH password prompts; static IPs for predictability.
- **Separate concerns** — VM creation, context setup and VM deletion are separate.
- **No templates** — import the Rocky qcow2 image directly, unless templates become useful.
- **Destructive actions are explicit** — deletion is a separate, confirmed script.

## Requirements

Run the scripts **on the Proxmox VE host as `root`** (or a user allowed to run `qm`).
They are not meant to run from your laptop.

| Requirement | Notes |
|---|---|
| Proxmox VE | `qm` available; defaults assume storage `local-lvm` and bridge `vmbr0` |
| Rocky Linux 10 qcow2 | Default path below; the script offers to download it if missing |
| Admin SSH key pair | Private + public keys used for provisioning and VM login |
| Free static IPs | Defaults assume `192.168.88.0/24`; gateway `192.168.88.1` |
| Internet access from VMs | Needed for DNF, npm, Composer, Maven and start.spring.io |
| Host tools | Bash 4+, `curl` or `wget`, `ssh`, `ssh-keygen` |

The admin key pair defaults to:

```
/root/.ssh/id_ed25519_vm_admin
/root/.ssh/id_ed25519_vm_admin.pub
```

Generate it once if it does not exist:

```bash
ssh-keygen -t ed25519 -N '' -f /root/.ssh/id_ed25519_vm_admin
```

## Quick start

On the Proxmox host:

```bash
git clone <repository-url> ~/gen_scripts
cd ~/gen_scripts
```

Create a plain development VM (VM + base shell only):

```bash
./create-vm.sh
```

Or go straight to a prepared context — each one provisions its own VM:

```bash
./create-frontend-angular.sh
./create-frontend-react.sh
./create-backend-express.sh
./create-backend-laravel.sh
./create-backend-spring-boot.sh
./create-db-postgresql.sh
./create-db-mariadb.sh
./create-db-mongodb.sh
```

Delete a VM later:

```bash
./delete-vm.sh
```

Every script prints a configuration summary and asks for confirmation before
changing anything. The VM ID is validated, must be unused, and must not already
own the chosen IP.

## What a context script does

```text
create-*.sh
   │
   ├─ prompts               VM name, VM ID, IP, cores, memory, disk, project/DB
   ├─ provision_vm          qm create → importdisk → resize → Cloud-Init → start
   ├─ wait_for_ssh          admin key, up to 180 s, progress dots
   ├─ setup_dev_shell       DNF update, CRB/EPEL, git/bat/rg, eza, starship, aliases
   ├─ runtime               Node / PHP / Java
   ├─ optional local DB     PostgreSQL, MariaDB or MongoDB on the same VM
   ├─ scaffold              application files + systemd unit
   └─ optional git init     local repository only (no remote, no GitHub SSH flow)
```

## Context catalog

| Script | Default VM | Project / DB | Runtime | Service | Port |
|---|---|---|---|---|---|
| `create-vm.sh` | `dev` | — | — | — | — |
| `create-frontend-angular.sh` | `angular-dev` | `angular-app` | Node 24 + Angular CLI | `ng serve` | 4200 |
| `create-frontend-react.sh` | `react-dev` | `react-app` | Node 24 + Vite + React TS | `vite` | 5173 |
| `create-backend-express.sh` | `express-dev` | `express-api` | Node 24 + Express + TypeScript | `<project>.service` | 3000 |
| `create-backend-laravel.sh` | `laravel-dev` | `laravel-app` | PHP 8.4 + Composer | `<project>.service` | 8000 |
| `create-backend-spring-boot.sh` | `spring-boot-dev` | `spring-boot-api` | Java 25 + Maven | `<project>.service` | 8080 |
| `create-db-postgresql.sh` | `postgresql-dev` | `devdb` | PostgreSQL 15 / 16 / 17 | `postgresql-<version>` | 5432 |
| `create-db-mariadb.sh` | `mariadb-dev` | `devdb` | MariaDB 10.11 / 11.4 | `mariadb` | 3306 |
| `create-db-mongodb.sh` | `mongodb-dev` | `devdb` | MongoDB 7.0 / 8.0 | `mongod` | 27017 |

Project files live in `/home/dev/<project>`; backend units are named after the
project. See [docs/contexts.md](docs/contexts.md) for prompts and exact behavior.

All three backends expose `GET /health`. Without a database it answers
`{"status":"ok","database":{"engine":"none","status":"not_configured"}}`.
With a local database it pings the engine and reports its name, host, port,
server version and latency — never the password:

```bash
curl -s http://<VM-IP>:<port>/health
```

## Defaults

Defined in [`lib/config.sh`](lib/config.sh):

| Setting | Default |
|---|---|
| Developer user | `dev` |
| Storage / bridge / gateway | `local-lvm` / `vmbr0` / `192.168.88.1` |
| Static IP suggestion | `192.168.88.<VMID>/24` |
| Machine / BIOS / CPU / OS type | `q35` / `seabios` / `host` / `l26` |
| CPU cores | 6 |
| Memory | 16G |
| Disk | 20G |
| Rocky image | `/var/lib/vz/template/qcow2/Rocky-10-GenericCloud-Base.latest.x86_64.qcow2` |
| SSH wait timeout | 180 s |
| Shell tools | eza 0.23.5, Starship, bat, ripgrep, git |
| Git defaults | `dev` / `dev@localhost` |

Changing `lib/config.sh` changes every context script. Version-specific values
live next to their runtime: `lib/runtime-node.sh` (Node), `lib/runtime-php.sh`
(PHP), `lib/runtime-java.sh` (Java), `lib/app-spring-boot.sh` (Spring Boot).
Database versions are chosen interactively in the scripts.

## Accessing a VM

No password is configured for SSH. Use the admin key from the Proxmox host:

```bash
ssh -i /root/.ssh/id_ed25519_vm_admin dev@<VM-IP>
```

The script's final summary prints this exact command. A plain `ssh dev@<IP>`
will fail with `Permission denied (publickey)` unless `/root/.ssh/id_ed25519_vm_admin`
is loaded in your agent or the VM has another authorized key.

To use your own key instead, append it inside the VM:

```bash
echo '<your-public-key>' >> ~/.ssh/authorized_keys
```

There is no console password by default. For console/UI debugging, set one
inside the VM:

```bash
sudo passwd dev
```

or from the Proxmox host (applied through Cloud-Init, reboot the VM afterwards):

```bash
qm set <VMID> --cipassword '<password>'
```

## Databases

Backends can optionally provision a database **on the same VM** (default: no).
Database VMs use the same engine installers and expose credentials in a final
summary.

Credential naming is deterministic and derived from the database/project name:

| Item | Rule | Example (`devdb`) |
|---|---|---|
| Database | lowercase, `-` → `_`, other non-alphanumerics → `_` | `devdb` |
| User | `<database>_user` | `devdb_user` |
| Password | `<database>_secret` | `devdb_secret` |

These are development credentials, not secrets to reuse elsewhere.

When a backend opts into a local database, the script now provisions the
database **before** scaffolding the app and wires the connection so the
scaffold can report it:

- **Express** writes a mode-`600` `.env`, installs the matching driver
  (`pg`, `mysql2` or `mongodb`), and reads it with Node's `process.loadEnvFile()`.
- **Laravel** writes the connection to `.env` and runs `php artisan migrate`
  for PostgreSQL/MariaDB. MongoDB uses the PHP extension for `/health` only;
  Laravel's own session/cache stay on SQLite (no Laravel MongoDB package).
- **Spring Boot** writes `.env` (loaded by the systemd `EnvironmentFile`) and
  adds the matching starter/driver. `application.properties` references the
  environment variables, so credentials are not committed.

The `/health` endpoint reports connectivity and server version. It does not
create models, queries or application tables beyond Laravel's default
migrations. To point an app at a **standalone** database VM, use the same
variables manually and set the host to that VM's IP.

For a standalone database server, run the matching `create-db-*.sh` and connect
from the app VM over the network. See [docs/contexts.md](docs/contexts.md) for
connection examples and caveats (MongoDB authentication is **not** enabled).

## Safety

- `delete-vm.sh` lists VMs, protects VMID `100` by default, asks for confirmation
  (default **no**), performs a graceful shutdown (60 s) with an explicit force
  prompt, then runs `qm destroy --purge`.
- Override protected VMIDs with a space-separated environment variable:

  ```bash
  PROTECTED_VMIDS_OVERRIDE="100 101 102" ./delete-vm.sh
  ```

- Provisioning validates VMID, IP, cores, disk, image and SSH keys before creating
  anything. Backend scaffolds refuse to run if their project directory already exists.

## Limitations

- Application ports (3000, 4200, 5173, 8000, 8080) are **not** opened in the guest
  firewall automatically; database ports are opened only when `firewalld` is active.
- MongoDB creates a database user but does not enable `security.authorization`, so
  credentials are not enforced. It is a development convenience, not hardened.
- Frontends are scaffolded without installing `node_modules` (Angular uses
  `--skip-install`; Vite's creator does not install). Run `npm install` in the project.
- `/health` always returns HTTP 200 with application-level status (`ok` or
  `degraded`); use `database.status` to distinguish a live database from an
  unreachable one. It checks connectivity and version, not business data.
- Laravel's MongoDB option is health-check only: the app keeps SQLite for its own
  session/cache tables unless you add `mongodb/laravel-mongodb` yourself.
- No remote Git repository is configured; initialization is local only.
- Versions pin the tools current at the time of writing; upstream changes (NodeSource,
  Remi, PGDG, start.spring.io) may require updates.
- Only Rocky Linux 10 provisioning is implemented.

## Adding a context

Create a shared library function set and a thin `create-<type>-<name>.sh` wrapper.
The conventions, library contract and a step-by-step template are in
[docs/internals.md](docs/internals.md).
