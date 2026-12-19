#!/usr/bin/env bash

# ==============================================================================
# Spring Boot application scaffold
# ==============================================================================

SPRING_BOOT_VERSION="4.1.1"

create_spring_boot_project() {
  local project_name="$1"

  if run_remote test -e "/home/${DEV_USER}/${project_name}"; then
    error "Project directory already exists on VM: /home/${DEV_USER}/${project_name}"
  fi

  log_info "Creating Spring Boot project '${project_name}'..."
  run_remote bash -s -- "$project_name" "$DEV_USER" "$SPRING_BOOT_VERSION" \
    "${DATABASE_ENGINE:-}" "${DB_NAME:-}" "${DB_USER:-}" "${DB_PASS:-}" \
    "${DB_HOST:-127.0.0.1}" "${DB_PORT:-}" <<'REMOTE'
set -euo pipefail
PROJECT_NAME="$1"
DEV_USER="$2"
SPRING_BOOT_VERSION="$3"
DB_ENGINE="$4"
DB_NAME="$5"
DB_USER="$6"
DB_PASS="$7"
DB_HOST="${8:-127.0.0.1}"
DB_PORT="${9:-}"
PROJECT_DIR="/home/${DEV_USER}/${PROJECT_NAME}"

case "$DB_ENGINE" in
  "") DEPENDENCIES="web" ;;
  postgresql) DEPENDENCIES="web,jdbc,postgresql" ;;
  mariadb) DEPENDENCIES="web,jdbc,mariadb" ;;
  mongodb) DEPENDENCIES="web,data-mongodb" ;;
  *) echo "Unsupported database engine: ${DB_ENGINE}" >&2; exit 1 ;;
esac

generate() {
  local boot_version="$1"
  local output="$2"
  local args=(
    --data-urlencode "type=maven-project"
    --data-urlencode "language=java"
    --data-urlencode "baseDir=${PROJECT_NAME}"
    --data-urlencode "groupId=com.example"
    --data-urlencode "artifactId=${PROJECT_NAME}"
    --data-urlencode "name=${PROJECT_NAME}"
    --data-urlencode "description=Spring Boot application"
    --data-urlencode "packageName=com.example.app"
    --data-urlencode "packaging=jar"
    --data-urlencode "javaVersion=25"
    --data-urlencode "dependencies=${DEPENDENCIES}"
  )

  if [[ -n "$boot_version" ]]; then
    args+=(--data-urlencode "bootVersion=${boot_version}")
  fi

  curl -fsSL -G "${args[@]}" "https://start.spring.io/starter.zip" -o "$output"
}

if ! generate "$SPRING_BOOT_VERSION" "/tmp/${PROJECT_NAME}.zip"; then
  echo "Spring Boot ${SPRING_BOOT_VERSION} is not available, using the current default..." >&2
  generate "" "/tmp/${PROJECT_NAME}.zip"
fi

mkdir -p "/home/${DEV_USER}"

unzip -q \
  "/tmp/${PROJECT_NAME}.zip" \
  -d "/home/${DEV_USER}"

rm -f "/tmp/${PROJECT_NAME}.zip"

cd "$PROJECT_DIR"

chmod +x mvnw

mkdir -p "src/main/java/com/example/app"

cat > "src/main/java/com/example/app/ApiController.java" <<'EOF'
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

if [ -z "$DB_ENGINE" ]; then
  cat > "src/main/java/com/example/app/HealthController.java" <<'EOF'
package com.example.app;

import java.util.Map;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class HealthController {

  @GetMapping("/health")
  public Map<String, Object> health() {
    return Map.<String, Object>of(
      "status", "ok",
      "database", Map.of("engine", "none", "status", "not_configured")
    );
  }
}
EOF
elif [ "$DB_ENGINE" = "mongodb" ]; then
  cat > "src/main/java/com/example/app/HealthController.java" <<EOF
package com.example.app;

import java.util.LinkedHashMap;
import java.util.Map;

import org.bson.Document;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class HealthController {

  private final MongoTemplate mongo;

  public HealthController(MongoTemplate mongo) {
    this.mongo = mongo;
  }

  @GetMapping("/health")
  public Map<String, Object> health() {
    Map<String, Object> database = new LinkedHashMap<>();
    database.put("engine", "${DB_ENGINE}");
    database.put("host", env("DB_HOST", "127.0.0.1"));
    database.put("port", Integer.parseInt(env("DB_PORT", "${DB_PORT}")));
    database.put("database", env("DB_NAME", ""));

    long started = System.nanoTime();

    try {
      mongo.getDb().runCommand(new Document("ping", 1));
      Document info = mongo.getDb().runCommand(new Document("buildInfo", 1));
      database.put("status", "live");
      database.put("version", info.getString("version"));
    } catch (Exception e) {
      database.put("status", "down");
      database.put("error", e.getMessage());
    }

    database.put("latencyMs", (System.nanoTime() - started) / 1_000_000);

    Map<String, Object> body = new LinkedHashMap<>();
    body.put("status", "down".equals(database.get("status")) ? "degraded" : "ok");
    body.put("database", database);
    return body;
  }

  private static String env(String name, String fallback) {
    String value = System.getenv(name);
    return value == null || value.isBlank() ? fallback : value;
  }
}
EOF
else
  cat > "src/main/java/com/example/app/HealthController.java" <<EOF
package com.example.app;

import java.util.LinkedHashMap;
import java.util.Map;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class HealthController {

  private final JdbcTemplate jdbc;

  public HealthController(JdbcTemplate jdbc) {
    this.jdbc = jdbc;
  }

  @GetMapping("/health")
  public Map<String, Object> health() {
    Map<String, Object> database = new LinkedHashMap<>();
    database.put("engine", "${DB_ENGINE}");
    database.put("host", env("DB_HOST", "127.0.0.1"));
    database.put("port", Integer.parseInt(env("DB_PORT", "${DB_PORT}")));
    database.put("database", env("DB_NAME", ""));

    long started = System.nanoTime();

    try {
      String version = jdbc.queryForObject("select version()", String.class);
      database.put("status", "live");
      database.put("version", version);
    } catch (Exception e) {
      database.put("status", "down");
      database.put("error", e.getMessage());
    }

    database.put("latencyMs", (System.nanoTime() - started) / 1_000_000);

    Map<String, Object> body = new LinkedHashMap<>();
    body.put("status", "down".equals(database.get("status")) ? "degraded" : "ok");
    body.put("database", database);
    return body;
  }

  private static String env(String name, String fallback) {
    String value = System.getenv(name);
    return value == null || value.isBlank() ? fallback : value;
  }
}
EOF
fi

if [ -n "$DB_ENGINE" ]; then
  {
    echo "DB_ENGINE=${DB_ENGINE}"
    echo "DB_HOST=${DB_HOST}"
    echo "DB_PORT=${DB_PORT}"
    echo "DB_NAME=${DB_NAME}"
    echo "DB_USER=${DB_USER}"
    echo "DB_PASS=${DB_PASS}"
  } > .env
  chmod 600 .env
  sudo chcon -t etc_t .env 2>/dev/null || true

  case "$DB_ENGINE" in
    postgresql) DB_URL="jdbc:postgresql://\${DB_HOST:127.0.0.1}:\${DB_PORT:5432}/\${DB_NAME}" ;;
    mariadb) DB_URL="jdbc:mariadb://\${DB_HOST:127.0.0.1}:\${DB_PORT:3306}/\${DB_NAME}" ;;
    mongodb) DB_URL="mongodb://\${DB_USER}:\${DB_PASS}@\${DB_HOST:127.0.0.1}:\${DB_PORT:27017}/\${DB_NAME}" ;;
  esac

  {
    echo
    echo "# Local development database (credentials come from .env / systemd)"
    if [ "$DB_ENGINE" = "mongodb" ]; then
      echo "spring.data.mongodb.uri=${DB_URL}"
    else
      echo "spring.datasource.url=${DB_URL}"
      echo "spring.datasource.username=\${DB_USER}"
      echo "spring.datasource.password=\${DB_PASS}"
    fi
  } >> src/main/resources/application.properties

  grep -qxF '.env' .gitignore 2>/dev/null || echo '.env' >> .gitignore
fi

if [ -n "$DB_ENGINE" ]; then
  ENV_FILE_LINE="EnvironmentFile=${PROJECT_DIR}/.env"
else
  ENV_FILE_LINE=""
fi

cat <<EOF | sudo tee "/etc/systemd/system/${PROJECT_NAME}.service" >/dev/null
[Unit]
Description=Spring Boot Backend API (${PROJECT_NAME})
After=network.target

[Service]
Type=simple
User=${DEV_USER}
WorkingDirectory=${PROJECT_DIR}
ExecStart=/usr/bin/mvn spring-boot:run
Restart=always
Environment=JAVA_HOME=/usr/lib/jvm/java-25-openjdk
Environment=SERVER_PORT=8080
${ENV_FILE_LINE}

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable "${PROJECT_NAME}.service"
sudo systemctl start "${PROJECT_NAME}.service"
REMOTE

  log_success "Spring Boot project created."
}
