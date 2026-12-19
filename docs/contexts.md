# Context reference

Every `create-*.sh` script is interactive, takes no arguments and follows the
same shape: prompts → configuration summary → confirmation → provisioning →
context setup → final summary. This document describes what each context adds.

## Common prompts

| Prompt | Default | Notes |
|---|---|---|
| VM name | Script-specific (e.g. `angular-dev`) | Proxmox VM name |
| VM ID | — | Required, numeric, ≥ 100, must not exist |
| Static IP | `192.168.88.<VMID>` | Must be valid IPv4 and not used by another VM |
| CPU cores | `6` | Positive integer |
| Memory | `16G` | Supports `16G`, `16384`, `16384M` |
| Disk size | `20G` | Must end in `G` or `T` |

The configuration summary shows storage, bridge, image and user, then asks for
confirmation (`Y/n`, default yes). Nothing is created before that point.

All context scripts then:

1. provision and start the VM with Cloud-Init (`dev` user, admin SSH key, static IP),
2. wait for SSH (up to 180 s),
3. configure the developer shell described in [internals](internals.md),
4. install the runtime and scaffold the context,
5. optionally provision a local database (backends only),
6. optionally initialize a local Git repository.

## Base VM — `create-vm.sh`

Provisioning only: Rocky VM + developer shell. No runtime, no project, no database.

- Default VM name: `dev`
- Useful when you want to install or explore something manually.

## Frontends

Both frontends install Node.js 24 from NodeSource and scaffold into
`/home/dev/<project>`. Neither creates a systemd unit: you run the dev server
interactively.

### `create-frontend-angular.sh`

| Item | Value |
|---|---|
| Default VM / project | `angular-dev` / `angular-app` |
| Scaffold | `npx @angular/cli@latest new <project> --routing --style css --skip-git --skip-install --defaults` |
| Dev server | `ng serve --host 0.0.0.0` (script `start` rewritten) |
| Port | `4200` |
| Extra prompts | Project name, Git initialization, Git name/email |

Dependencies are **not** installed (`--skip-install`). After connecting:

```bash
cd /home/dev/angular-app
npm install
npm start
```

### `create-frontend-react.sh`

| Item | Value |
|---|---|
| Default VM / project | `react-dev` / `react-app` |
| Scaffold | `npm create vite@latest <project> -- --template react-ts` |
| Dev server | `vite --host 0.0.0.0` (`dev` and `start` scripts) |
| Port | `5173` |
| Extra prompts | Project name, Git initialization, Git name/email |

Vite creates the files but does not install dependencies:

```bash
cd /home/dev/react-app
npm install
npm run dev
```

## Backends

Backends share a second phase of prompts:

1. **Project name** (default per script).
2. **Optional local database** — default **no**. If yes: engine (PostgreSQL,
   MariaDB, MongoDB) and version. The database and credentials derive from the
   project name (see [databases](#databases)).
3. **Initialize Git repository?** — default yes. Prompts for Git name/email
   (`dev` / `dev@localhost` by default). Initialization is local only.

Each scaffold refuses to run if `/home/dev/<project>` already exists.

### `create-backend-express.sh`

| Item | Value |
|---|---|
| Default VM / project | `express-dev` / `express-api` |
| Runtime | Node.js 24 (`lib/runtime-node.sh`) |
| Stack | Express + TypeScript, `tsx` watcher |
| Service | `express-api.service` (systemd) |
| Port | `3000` |
| Root route | `GET /` → `{"message":"Express API is running"}` |
| Health route | `GET /health` → database status and version |

Scaffold details:

- `npm init -y`, installs `express`, and dev-installs `@types/express`,
  `@types/node`, `tsx`, `typescript`.
- With a local database, also installs only the matching driver: `pg`,
  `mysql2` or `mongodb`.
- `package.json` scripts: `dev` (`tsx watch src/index.ts`), `build` (`tsc`),
  `start` (`node dist/index.js`); `"type": "module"`.
- `tsconfig.json` targets ES2022 / NodeNext.
- Database settings live in `.env` (mode `600`, git-ignored) and are read with
  `process.loadEnvFile()`. `.gitignore` covers `node_modules/`, `dist/`, `.env`.
- `src/db-health.ts` performs a live ping per request and reports the server
  version; the password is never returned.
- Systemd unit runs `/usr/bin/npm run dev` with `PORT=3000`,
  `NODE_ENV=development`, `Restart=always`.

```bash
cd /home/dev/express-api
npm run dev
sudo systemctl status express-api.service
curl http://127.0.0.1:3000
curl http://127.0.0.1:3000/health
```

### `create-backend-laravel.sh`

| Item | Value |
|---|---|
| Default VM / project | `laravel-dev` / `laravel-app` |
| Runtime | PHP 8.4 (Remi) + Composer |
| Stack | `composer create-project laravel/laravel` |
| Service | `laravel-app.service` (systemd) |
| Port | `8000` |
| URL | `http://<VM-IP>:8000` |
| Health route | `GET /health` → database status and version |

Scaffold details:

- PHP extensions: `cli`, `common`, `mbstring`, `xml`, `curl`, `zip`, `bcmath`,
  `pdo`, `opcache`, `mysqlnd`, `pgsql`, plus `unzip`.
- With MongoDB selected, installs `php-pecl-mongodb` from the Remi `php84`
  repository for the health check.
- Composer is installed to `/usr/local/bin/composer` with SHA-384 signature
  verification of the installer.
- A local database writes its connection to `.env` (mode `600`); PostgreSQL and
  MariaDB run `php artisan migrate`. MongoDB keeps Laravel's own
  session/cache/database tables on SQLite (no Laravel MongoDB package).
- Systemd unit runs `/usr/bin/php artisan serve --host=0.0.0.0 --port=8000`
  with `APP_ENV=local` and `Restart=always`.

```bash
cd /home/dev/laravel-app
php artisan serve --host=0.0.0.0
sudo systemctl status laravel-app.service
curl http://127.0.0.1:8000
curl http://127.0.0.1:8000/health
```

### `create-backend-spring-boot.sh`

| Item | Value |
|---|---|
| Default VM / project | `spring-boot-dev` / `spring-boot-api` |
| Runtime | Java 25 OpenJDK + Maven 3.9.9 (AppStream) |
| Stack | Maven project from start.spring.io, Spring Boot 4.1.1 |
| Service | `spring-boot-api.service` (systemd) |
| Port | `8080` |
| Root route | `GET /` → `{"message":"Spring Boot API is running"}` |
| Health route | `GET /health` → database status and version |

Scaffold details:

- Generates `type=maven-project`, `language=java`, `javaVersion=25`,
  group `com.example`, package `com.example.app`.
- Dependencies follow the database: `web` (none), `web,jdbc,postgresql`,
  `web,jdbc,mariadb`, or `web,data-mongodb`.
- Pinned to Spring Boot `4.1.1`; if that version is unavailable the script
  retries without `bootVersion` and uses start.spring.io's current default.
- Adds `ApiController.java` returning the JSON status message (the plain `web`
  starter has no controllers) and an engine-specific `HealthController.java`.
- A local database writes `.env` (mode `600`, git-ignored) with the connection
  variables. `application.properties` references those variables and the unit
  loads them with `EnvironmentFile`. The file is labelled `etc_t` so systemd can
  read it under SELinux; credentials stay out of the repository.
- Installs Maven system-wide and runs the service with `/usr/bin/mvn`
  (see [SELinux note](troubleshooting.md#systemd-service-fails-with-203exec)).
- Unit sets `JAVA_HOME=/usr/lib/jvm/java-25-openjdk`, `SERVER_PORT=8080`,
  `Restart=always`.

The first service start downloads Maven plugins and dependencies, so give it a
minute:

```bash
sudo journalctl -u spring-boot-api.service -f
curl http://127.0.0.1:8080
curl http://127.0.0.1:8080/health
```

## Databases

Database scripts provision a dedicated VM, install the engine, create one
database and one user, and print connection details. They do not scaffold an app.

### Credential derivation

For a database name (or backend project name) `n`:

```text
slug   = lowercase(n), '-' -> '_', non [a-z0-9_] -> '_'
DB     = slug
USER   = slug + "_user"
PASS   = slug + "_secret"
```

Example: `My App-1` → `my_app_1`, user `my_app_1_user`, password `my_app_1_secret`.

### PostgreSQL — `create-db-postgresql.sh`

| Item | Value |
|---|---|
| Default VM / DB | `postgresql-dev` / `devdb` |
| Versions | 17 (default), 16, 15 |
| Repository | PGDG EL-10 (`pgdg-redhat-repo-latest`) |
| Service | `postgresql-<version>` |
| Port | `5432` |

The installer disables the distro PostgreSQL module, installs
`postgresql<ver>-server` and `-contrib`, initializes the cluster if needed,
sets `listen_addresses = '*'`, switches local/host authentication to `md5`
(keeping `peer` for the `postgres` user), appends a `0.0.0.0/0 md5` rule, opens
`5432` if `firewalld` is active, then creates the role (with `CREATEDB`) and the
database owned by it.

PGDG keeps versioned binaries under `/usr/pgsql-<version>/bin`:

```bash
# Inside the VM, as the postgres user
sudo -u postgres /usr/pgsql-17/bin/psql

# Remote (with a PostgreSQL client)
psql "host=<VM-IP> port=5432 dbname=devdb user=devdb_user password=devdb_secret"
```

### MariaDB — `create-db-mariadb.sh`

| Item | Value |
|---|---|
| Default VM / DB | `mariadb-dev` / `devdb` |
| Versions | 11.4 LTS (default), 10.11 LTS |
| Repository | MariaDB Foundation, `rhel/10` |
| Service | `mariadb` |
| Port | `3306` |

Installs `MariaDB-server` and `MariaDB-client`, sets `bind-address = 0.0.0.0`
when the config file exists, creates the database, creates the user for both
`localhost` and `%`, grants all privileges on that database, flushes privileges,
and opens `3306` if `firewalld` is active.

```bash
# Inside the VM
sudo mariadb

# Remote
mariadb --host=<VM-IP> --port=3306 --user=devdb_user --password='devdb_secret' devdb
```

### MongoDB — `create-db-mongodb.sh`

| Item | Value |
|---|---|
| Default VM / DB | `mongodb-dev` / `devdb` |
| Versions | 8.0 (default), 7.0 |
| Repository | MongoDB `redhat/9` repository (compatible with EL 10) |
| Service | `mongod` |
| Port | `27017` |

Installs `mongodb-org`, binds to `0.0.0.0`, creates a user with the `dbOwner`
role using `mongosh` (falling back to `mongo`), and opens `27017` if
`firewalld` is active.

```bash
# Inside the VM
mongosh

# Remote
mongosh "mongodb://devdb_user:devdb_secret@<VM-IP>:27017/devdb"
```

> **Known limitation:** the installer creates the user but does **not** enable
> `security.authorization` in `/etc/mongod.conf`. MongoDB therefore accepts
> unauthenticated connections. Credentials are useful for application config and
> for later hardening, but they are not enforced by the server. See
> [troubleshooting](troubleshooting.md#mongodb-ignores-credentials).

### Local database for backends

Choosing a local database in a backend script runs the same installer **on the
backend VM**, before the application scaffold, and wires the app to it over
`127.0.0.1`:

| Engine | Host | Port |
|---|---|---|
| PostgreSQL | `127.0.0.1` | 5432 |
| MariaDB | `127.0.0.1` | 3306 |
| MongoDB | `127.0.0.1` | 27017 |

Each backend then exposes `GET /health`, which pings the engine per request:

```json
{
  "status": "ok",
  "database": {
    "engine": "postgresql",
    "status": "live",
    "host": "127.0.0.1",
    "port": 5432,
    "database": "devdb",
    "version": "PostgreSQL 16.x",
    "latencyMs": 3
  }
}
```

`status` is `ok` when the database answers and `degraded` when it is `down`
(the HTTP code stays `200`); without a database the object is
`{"engine":"none","status":"not_configured"}`. The password is never included.
`.env` files are mode `600` and git-ignored; connection variables are also
documented in [internals](internals.md#database-wiring).

## Deleting a VM — `delete-vm.sh`

- Lists all VMs with ID, name and status (`protected` is shown for protected IDs).
- Default-protected VMID: `100`. Override with
  `PROTECTED_VMIDS_OVERRIDE="100 101" ./delete-vm.sh`.
- Requires an existing VMID ≥ 100 that is not protected.
- Confirmation defaults to **no**.
- If running, requests a graceful `qm shutdown` and waits 60 s; offers an
  explicit force-stop prompt on timeout or failure.
- Finally runs `qm destroy <VMID> --purge` and verifies the VM is gone.
