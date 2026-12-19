# Troubleshooting

Symptoms seen while using these scripts, with the checks and fixes that worked.
Run everything below on the Proxmox host unless stated otherwise.

## Quick reference

| Symptom | Likely cause | Jump to |
|---|---|---|
| `SSH did not become available within 180 seconds` | VM still booting, Cloud-Init not applied, wrong network | [SSH never becomes available](#ssh-never-becomes-available) |
| `Permission denied (publickey)` | Plain `ssh` without the admin key | [SSH permission denied](#ssh-permission-denied-publickey) |
| `status=203/EXEC` for a service | SELinux blocks executing a file under `/home` | [Systemd service fails with 203/EXEC](#systemd-service-fails-with-203exec) |
| `Failed to load environment files: Permission denied` | SELinux cannot read `.env` under `/home` | [Spring Boot env file permission denied](#spring-boot-env-file-permission-denied) |
| DNF fails with a missing cache RPM | Transient cache race | [DNF errors](#dnf-errors) |
| Service answers `404` at `/` | Scaffold has no controller/route | [Spring Boot 404](#spring-boot-returns-404) |
| Browser cannot reach an app port | Guest or Proxmox firewall | [App port unreachable](#app-port-unreachable) |
| MongoDB accepts connections without a password | Authorization not enabled | [MongoDB ignores credentials](#mongodb-ignores-credentials) |
| `/health` shows `database.status: down` | Service stopped, wrong credentials, unreachable host | [Database health reports down](#database-health-reports-down) |
| Re-run fails with "VMID already in use" / "IP already configured" / project exists | Previous VM or project still present | [Re-running a script](#re-running-a-script) |

## SSH never becomes available

The wait loop runs for `SSH_TIMEOUT` (180 s) and then aborts. The VM may still
be booting or Cloud-Init may not have applied the key/network.

Check the VM and its network presence:

```bash
qm status <VMID>
qm config <VMID> | grep -E 'ipconfig|ciuser|sshkeys'
qm agent <VMID> ping          # only works once the guest agent is up
ip neigh | grep <VM-IP>       # FAILED means no ARP response yet
```

Open the Proxmox console and check inside the VM:

```bash
ip a
ip r
sudo cloud-init status --long
sudo journalctl -u cloud-init --no-pager | tail -50
sudo systemctl status sshd --no-pager
```

If Cloud-Init did not apply, refresh it from the host and reboot:

```bash
qm cloudinit update <VMID>
qm reboot <VMID>
```

Other things to verify:

- The IP is inside the VM's subnet and does not collide with another host.
- The bridge is correct (`vmbr0` by default) and the VM NIC is connected.
- The gateway in `lib/config.sh` matches your network.

If the VM stays unreachable after a retry, delete it and recreate:

```bash
./delete-vm.sh
```

## SSH permission denied (publickey)

A plain login fails because the VM only authorizes the admin key:

```text
dev@<ip>: Permission denied (publickey,gssapi-keyex,gssapi-with-mic)
```

Use the key explicitly:

```bash
ssh -i /root/.ssh/id_ed25519_vm_admin dev@<VM-IP>
```

Also check:

- `/root/.ssh/id_ed25519_vm_admin` exists and is readable by the user running `ssh`.
- The public key was injected: `qm config <VMID> | grep sshkeys` or, from the
  console, `cat /home/dev/.ssh/authorized_keys`.
- You are not relying on an SSH agent that offers a different key first; the
  scripts use `IdentitiesOnly=yes`.

After a VM is recreated with the same IP, remove a stale host key if needed:

```bash
ssh-keygen -R <VM-IP>
```

(The scripts already do this before waiting for SSH.)

## Systemd service fails with 203/EXEC

Symptom:

```text
Process: ... ExecStart=/home/dev/<project>/<script> ... (code=exited, status=203/EXEC)
```

On Rocky Linux, SELinux runs services as `init_t`, which **may read and write**
files under `/home` (`user_home_t`) but **may not execute** them. The kernel log
shows the denial:

```bash
getenforce
sudo ausearch -m avc -ts today 2>/dev/null | grep -i <script-name>
```

Example denial:

```text
avc: denied { execute } ... scontext=...:init_t ... tcontext=...:user_home_t
```

Fixes, in order of preference:

1. **Run a system binary instead of a project script.** This is what the Spring
   Boot unit does: `ExecStart=/usr/bin/mvn spring-boot:run` rather than
   `/home/dev/.../mvnw`.
2. **Label the executable** if it must stay in the project (requires
   `policycoreutils-python-utils`):

   ```bash
   sudo semanage fcontext -a -t bin_t '/home/dev/<project>/<script>'
   sudo restorecon -v '/home/dev/<project>/<script>'
   ```

   A temporary alternative is `sudo chcon -t bin_t <path>`; the label can be lost
   on a relabel.

Express and Laravel work because their units execute `/usr/bin/npm` and
`/usr/bin/php`, not project files.

## Spring Boot env file permission denied

If the Spring Boot unit logs:

```text
Failed to load environment files: Permission denied
Failed to spawn 'start' task: Permission denied
Failed with result 'resources'
```

systemd cannot read `/home/dev/<project>/.env` because SELinux labels files
under `/home` as `user_home_t`. The scaffold now relabels the file to `etc_t`
so the `EnvironmentFile` directive works. For an existing VM:

```bash
sudo chcon -t etc_t /home/dev/<project>/.env
sudo systemctl daemon-reload
sudo systemctl restart <project>.service
```

Confirm with:

```bash
sudo systemctl status <project>.service --no-pager
curl -s http://127.0.0.1:8080/health
```

The password stays in the mode-`600` `.env`; only the label changes.

## DNF errors

DNF commands in `lib/shell.sh` and the installers retry up to 10 times, 5 s
apart, to survive transient lock/cache races. A recovered example:

```text
[Errno 2] No such file or directory:
'/var/cache/dnf/baseos-.../packages/kernel-core-....rpm'
```

If a run still fails:

```bash
sudo dnf clean all
sudo dnf makecache
```

If DNF is locked by another process, wait for it to finish (do not delete the
lock file while DNF is running), then re-run the script. The scripts are
idempotent for installed packages and skip work already done.

## Spring Boot returns 404

`/` returning a Spring-formatted 404 means the app is up but has no route. The
plain `web` starter from start.spring.io contains no controllers.

Current scaffold adds `src/main/java/com/example/app/ApiController.java`
(`GET /` → `{"message":"Spring Boot API is running"}`). If an older VM returns
404, add that file and restart:

```bash
cd /home/dev/spring-boot-api
mkdir -p src/main/java/com/example/app
cat > src/main/java/com/example/app/ApiController.java <<'EOF'
package com.example.app;

import java.util.Map;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class ApiController {
  @GetMapping("/")
  public Map<String, String> index() {
    return Map.of("message", "Spring Boot API is running");
  }
}
EOF
sudo systemctl restart spring-boot-api
```

The first service start is slow because Maven downloads plugins and
dependencies. Watch it and test:

```bash
sudo journalctl -u spring-boot-api -f
curl -i http://127.0.0.1:8080
```

Java/Maven checks:

```bash
java -version
mvn --version          # should report Java 25
sudo alternatives --config java
```

## App port unreachable

First prove the service listens inside the VM:

```bash
ss -tulpn | grep -E '3000|4200|5173|8000|8080'
curl -i http://127.0.0.1:<port>
sudo systemctl status <project>.service --no-pager
```

Then check the guest firewall:

```bash
sudo systemctl status firewalld --no-pager
sudo firewall-cmd --list-ports
```

The database installers open their ports only when `firewalld` is active; app
ports are not opened automatically. Open one with:

```bash
sudo firewall-cmd --add-port=8080/tcp --permanent
sudo firewall-cmd --reload
```

Finally, check the Proxmox firewall. VMs are created with `firewall=1` on the
NIC; if the datacenter/VM firewall is enabled, add an allow rule for the port or
temporarily disable it to isolate the problem.

## MongoDB ignores credentials

`create-db-mongodb.sh` creates a `dbOwner` user but leaves
`security.authorization` disabled in `/etc/mongod.conf`. The server therefore
accepts unauthenticated connections, and the printed Mongo connection string
works mostly because the database/user exist — not because the password is
enforced.

This is intentional for quick local development. To enforce authentication
(advanced; every client must then authenticate):

1. Create an admin user while authorization is still off:

   ```bash
   mongosh admin --eval 'db.createUser({user:"root",pwd:"<strong-password>",roles:["root"]})'
   ```

2. Create a key file and enable authorization:

   ```bash
   sudo openssl rand -base64 756 | sudo tee /etc/mongodb-keyfile >/dev/null
   sudo chmod 400 /etc/mongodb-keyfile
   sudo chown mongod:mongod /etc/mongodb-keyfile
   sudo sed -i '/^#security:/,$!b' /etc/mongod.conf   # inspect first; edit manually
   ```

   Add to `/etc/mongod.conf`:

   ```yaml
   security:
     authorization: enabled
     keyFile: /etc/mongodb-keyfile
   ```

3. Restart and reconnect with credentials:

   ```bash
   sudo systemctl restart mongod
   mongosh "mongodb://devdb_user:devdb_secret@127.0.0.1:27017/devdb"
   ```

For throwaway VMs, leaving it disabled is acceptable — just do not expose the VM
to an untrusted network.

## Database health reports down

All backends answer `GET /health`. A healthy database looks like:

```json
{"status":"ok","database":{"engine":"postgresql","status":"live","host":"127.0.0.1","port":5432,"database":"devdb","version":"PostgreSQL 16.x","latencyMs":3}}
```

`{"status":"degraded","database":{"status":"down","error":"..."}}` means the app
is up but the ping failed. Check, in order:

```bash
sudo systemctl status postgresql-<version> --no-pager   # or mariadb / mongod
sudo ss -tulpn | grep -E '5432|3306|27017'
curl -s http://127.0.0.1:<app-port>/health
```

- **Connection refused** → the engine is stopped or not listening on
  `127.0.0.1`; start it and confirm the port.
- **Authentication failed** → the `.env` credentials do not match. Re-derive
  them (`<slug>_user` / `<slug>_secret`) or reset the password inside the
  database. Existing users are **not** updated by a re-run.
- **Database does not exist** → create it, or delete the VM and scaffold again.
- **Spring Boot `degraded` while the DB is up** → the unit may not have loaded
  `.env`. Check `systemctl show <project> -p EnvironmentFiles` and
  `journalctl -u <project>`; `application.properties` only holds variable
  references (`${DB_HOST}`, …), so an empty environment breaks the URL.

Verify the app reads its configuration without echoing secrets:

```bash
sudo systemctl show <project>.service -p EnvironmentFiles
sudo -u dev grep -c '^DB_PASS=' /home/dev/<project>/.env   # count only, never print
```

Temporarily stop the database to confirm the endpoint degrades cleanly, then
start it again. `/health` always returns HTTP `200`; automation should inspect
`status`/`database.status`, not the HTTP code.

## PostgreSQL access from inside the VM

PGDG installs versioned binaries under `/usr/pgsql-<version>/bin`, which may not
be on `PATH`:

```bash
sudo -u postgres /usr/pgsql-17/bin/psql
```

Remote connections use standard `psql` on your client:

```bash
psql "host=<VM-IP> port=5432 dbname=devdb user=devdb_user password=devdb_secret"
```

If the connection is refused, check `listen_addresses`, `pg_hba.conf`, the
service state and the firewall:

```bash
sudo systemctl status postgresql-17 --no-pager
sudo ss -tulpn | grep 5432
sudo tail -n 20 /var/lib/pgsql/17/data/pg_hba.conf
```

## Re-running a script

Scripts validate before creating anything, so reusing values fails safely:

- `VMID <n> is already in use` → delete the VM or pick another ID.
- `IP <ip> is already configured for VM <id>` → delete/reconfigure that VM or pick another IP.
- `Project directory already exists on VM: /home/dev/<project>` → the scaffold
  refuses to overwrite. Delete the VM or choose a new project name.

Database installers are idempotent for installation and use `IF NOT EXISTS`
for the database/user, but they **do not reset existing passwords**. To change a
password, use SQL inside the VM.

## Console password

There is no console password by default. Set one inside the VM:

```bash
sudo passwd dev
```

Or from the Proxmox host through Cloud-Init (reboot afterwards):

```bash
qm set <VMID> --cipassword '<password>'
qm reboot <VMID>
```

## Useful diagnostics

```bash
qm list
qm config <VMID>
qm status <VMID>
qm agent <VMID> ping

journalctl -u <service>.service -f
systemctl status <service>.service --no-pager

sudo cloud-init status --long
sudo journalctl -u cloud-init --no-pager | tail -50

getenforce
sudo ausearch -m avc -ts today 2>/dev/null | tail -20

ss -tulpn
df -h
free -h
```
