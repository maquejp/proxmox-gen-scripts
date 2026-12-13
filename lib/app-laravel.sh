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
  run_remote bash -s -- "$project_name" "$DEV_USER" \
    "${DATABASE_ENGINE:-}" "${DB_NAME:-}" "${DB_USER:-}" "${DB_PASS:-}" \
    "${DB_HOST:-127.0.0.1}" "${DB_PORT:-}" <<'REMOTE'
set -euo pipefail
PROJECT_NAME="$1"
DEV_USER="$2"
DB_ENGINE="$3"
DB_NAME="$4"
DB_USER="$5"
DB_PASS="$6"
DB_HOST="${7:-127.0.0.1}"
DB_PORT="${8:-}"
PROJECT_DIR="/home/${DEV_USER}/${PROJECT_NAME}"

cd "/home/${DEV_USER}"

composer create-project laravel/laravel "$PROJECT_NAME" --no-interaction --prefer-dist

cd "$PROJECT_DIR"

if [ "$DB_ENGINE" = "mongodb" ]; then
  echo "Installing the PHP MongoDB extension..."
  sudo dnf install -y php-pecl-mongodb
fi

set_env() {
  local key="$1"
  local value="$2"

  if grep -q "^${key}=" .env; then
    sed -i "s|^${key}=.*|${key}=${value}|" .env
  else
    printf '%s=%s\n' "$key" "$value" >> .env
  fi
}

set_env DB_ENGINE "${DB_ENGINE:-none}"
set_env HEALTH_DB_ENGINE "${DB_ENGINE:-none}"

if [ -n "$DB_ENGINE" ]; then
  set_env HEALTH_DB_HOST "$DB_HOST"
  set_env HEALTH_DB_PORT "$DB_PORT"
  set_env HEALTH_DB_NAME "$DB_NAME"
  set_env HEALTH_DB_USER "$DB_USER"
  set_env HEALTH_DB_PASS "$DB_PASS"

  if [ "$DB_ENGINE" != "mongodb" ]; then
    case "$DB_ENGINE" in
      postgresql) DB_CONNECTION="pgsql" ;;
      mariadb) DB_CONNECTION="mysql" ;;
      *) echo "Unsupported database engine: ${DB_ENGINE}" >&2; exit 1 ;;
    esac

    set_env DB_CONNECTION "$DB_CONNECTION"
    set_env DB_HOST "$DB_HOST"
    set_env DB_PORT "$DB_PORT"
    set_env DB_DATABASE "$DB_NAME"
    set_env DB_USERNAME "$DB_USER"
    set_env DB_PASSWORD "$DB_PASS"

    php artisan migrate --force
  fi
fi

chmod 600 .env

cat >> routes/web.php <<'PHP'

Route::get('/health', function () {
    $engine = env('HEALTH_DB_ENGINE', 'none');

    if ($engine === '' || $engine === 'none') {
        return response()->json([
            'status' => 'ok',
            'database' => [
                'engine' => 'none',
                'status' => 'not_configured',
            ],
        ]);
    }

    $database = [
        'engine' => $engine,
        'host' => env('HEALTH_DB_HOST', '127.0.0.1'),
        'port' => (int) env('HEALTH_DB_PORT', 0),
        'database' => env('HEALTH_DB_NAME'),
    ];

    $started = microtime(true);

    try {
        if ($engine === 'mongodb') {
            $user = rawurlencode((string) env('HEALTH_DB_USER', ''));
            $password = rawurlencode((string) env('HEALTH_DB_PASS', ''));
            $host = env('HEALTH_DB_HOST', '127.0.0.1');
            $port = (int) env('HEALTH_DB_PORT', 27017);
            $name = (string) env('HEALTH_DB_NAME', '');

            $manager = new \MongoDB\Driver\Manager(
                "mongodb://{$user}:{$password}@{$host}:{$port}/" . rawurlencode($name)
            );
            $manager->executeCommand($name, new \MongoDB\Driver\Command(['ping' => 1]));

            $info = $manager
                ->executeCommand($name, new \MongoDB\Driver\Command(['buildInfo' => 1]))
                ->toArray();
            $database['version'] = $info[0]->version ?? null;
        } else {
            $pdo = \Illuminate\Support\Facades\DB::connection()->getPdo();
            $version = $pdo->query('select version()')->fetchColumn();
            $database['version'] = $version ?: null;
        }

        $database['status'] = 'live';
    } catch (\Throwable $e) {
        $database['status'] = 'down';
        $database['error'] = $e->getMessage();
    }

    $database['latencyMs'] = (int) round((microtime(true) - $started) * 1000);

    return response()->json([
        'status' => $database['status'] === 'down' ? 'degraded' : 'ok',
        'database' => $database,
    ]);
});
PHP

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
