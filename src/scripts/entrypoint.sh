#!/bin/bash

set -eu

APP_DIR="/var/www/html"
SOURCE_DIR="/opt/suitecrm"
PACKAGE_DIR="/opt/suitecrm-package"
VERSION_FILE="${APP_DIR}/.docker-version"
INIT_FILE="${APP_DIR}/.docker-initialized"
LOCK_FILE="${APP_DIR}/docker-init.lock"
INSTALLING_FILE="${APP_DIR}/.docker-installing"
UPGRADING_FILE="${APP_DIR}/.docker-upgrading"

###############################################################################
# Prints a log message to the standard output.
# Globals:
#   None
# Arguments:
#   One or more strings to be printed as a log message.
# Outputs:
#   A log message to the standard output.
###############################################################################
function log() {
  printf '[SuiteCRM] %s\n' "$*"
}

###############################################################################
# Prints an error message and returns an error status code.
# Globals:
#   None
# Arguments:
#   One or more strings to be printed as an error message.
# Outputs:
#   An error message to the error output.
# Returns:
#   1 as an error status code.
###############################################################################
function fail() {
  log "ERROR: $*" >&2
  exit 1
}

###############################################################################
# Checks whether an environment variable exists and is set.
# Globals:
#   None
# Arguments:
#   The name of an environment variable to check.
# Outputs:
#   An error message if the environment variable wasn't found or isn't set.
# Returns:
#   0 if the environment variable exists and is set
#   1 if the environment variable doesn't exist or isn't set
###############################################################################
function require_env() {
  [[ -n "$(printenv "$1")" ]] || fail "environment variable $1 not found!"
}

###############################################################################
# Checks whether SuiteCRM is installed and ready to use.
# Globals:
#   None
# Arguments:
#   None
# Returns:
#   0 if SuiteCRM is installed and ready to use.
#   1 if SuiteCRM is not fully installed or not ready to use.
###############################################################################
function is_installed() {
  gosu www-data /usr/local/bin/suitecrm-ready
}

###############################################################################
# Sets the permissions and ownership for the SuiteCRM files.
# Globals:
#   APP_DIR
# Arguments:
#   None
###############################################################################
function set_permissions() {
  log "setting file permissions"

  # Set ownership without dereferencing symbolic links.
  find "${APP_DIR}" \( -not -user www-data -o -not -group www-data \) \
    -exec chown -h www-data:www-data {} +

  # Set directory permissions and enable group inheritance.
  find "${APP_DIR}" -type d -not -perm 2755 -exec chmod 2755 {} +

  # Set regular file permissions, excluding files with special permissions.
  find "${APP_DIR}" -type f \
    -not -path "${APP_DIR}/bin/console" \
    -not -path "${APP_DIR}/.env.local" \
    -not -path "${APP_DIR}/public/legacy/config.php" \
    -not -path "${APP_DIR}/public/legacy/config_override.php" \
    -not -perm 0644 \
    -exec chmod 0644 {} +

  # Make the SuiteCRM console executable.
  find "${APP_DIR}/bin/console" -type f  -not -perm 0755 -exec chmod 0755 {} +

  set_config_permissions
}

###############################################################################
# Restricts access to sensitive SuiteCRM configuration files.
# Globals:
#   APP_DIR
# Arguments:
#   None
###############################################################################
function set_config_permissions() {
  local file
  for file in \
    "${APP_DIR}/.env.local" \
    "${APP_DIR}/public/legacy/config.php" \
    "${APP_DIR}/public/legacy/config_override.php"
  do
    if [[ -f "${file}" && ! -L "${file}" ]]; then
      chmod 0600 "${file}"
    fi
  done
}

###############################################################################
# Initializes a new SuiteCRM installation.
# Globals:
#   APP_DIR
#   INIT_FILE
#   LOCK_FILE
#   SUITECRM_VERSION
#   VERSION_FILE
# Arguments:
#   None
# Outputs:
#   Feedback on whether the SuiteCRM files have been initialized.
###############################################################################
function initialize_files() {
  if [[ -f "${INIT_FILE}" ]] && [[ -f "${VERSION_FILE}" ]]; then
    log "SuiteCRM files have already been initialized."
    return 0
  fi

  # An init marker without a version file is the result of an interrupted or
  # failed initialization. Remove it so an empty volume can be initialized
  # again. Volumes that contain files still fail the non-empty check below.
  if [[ -f "${INIT_FILE}" ]]; then
    log "Found incomplete initialization marker. Reinitializing."
    rm -f "${INIT_FILE}"
  fi

  if [[ -n "$(find "${APP_DIR}" -mindepth 1 -maxdepth 1 \
    ! -name "$(basename "${LOCK_FILE}")" -print -quit)" ]]; then
    fail "Volume is not empty and there is no initialization marker."
  fi

  log "Initializing SuiteCRM ${SUITECRM_VERSION}"

  cp -a "${SOURCE_DIR}/." "${APP_DIR}/"

  set_permissions

  printf '%s\n' "${SUITECRM_VERSION}" > "${VERSION_FILE}"

  touch "${INIT_FILE}"

  log "SuiteCRM files initialized."
}

###############################################################################
# Checks whether the first version is greater than the second version.
# Globals:
#   None
# Arguments:
#   Two version strings to compare.
# Returns:
#   0 if the first version is greater than the second version.
#   1 otherwise, including when both versions are equal.
###############################################################################
function version_greater() {
  [[ "$1" != "$2" ]] || return 1
  [[ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n1)" == "$1" ]]
}

###############################################################################
# Upgrades an existing SuiteCRM installation to the version in the image.
# Globals:
#   APP_DIR
#   PACKAGE_DIR
#   SUITECRM_AUTO_UPGRADE
#   SUITECRM_UPGRADE_METADATA_MERGE
#   SUITECRM_VERSION
#   UPGRADING_FILE
#   VERSION_FILE
# Arguments:
#   The currently installed SuiteCRM version.
# Outputs:
#   The progress and completion status of the upgrade.
###############################################################################
function upgrade_suitecrm() {
  local installed_version="$1"
  local target_name="SuiteCRM-${SUITECRM_VERSION}"
  local package_source="${PACKAGE_DIR}/${target_name}.zip"
  local upgrade_dir="${APP_DIR}/tmp/package/upgrade"
  local package_destination="${upgrade_dir}/${target_name}.zip"
  local metadata_merge="${SUITECRM_UPGRADE_METADATA_MERGE:-keep}"

  if [[ -f "${UPGRADING_FILE}" ]]; then
    fail "Previous upgrade did not complete. Manual inspection required."
  fi

  if ! is_installed; then
    fail "Cannot upgrade from ${installed_version} to ${SUITECRM_VERSION}: SuiteCRM is not installed."
  fi

  [[ -f "${package_source}" ]] \
    || fail "Upgrade package not found: ${package_source}"

  case "${metadata_merge}" in
    keep|override|merge) ;;
    *)
      fail "Invalid SUITECRM_UPGRADE_METADATA_MERGE='${metadata_merge}'. Use keep, override or merge."
      ;;
  esac

  log "Upgrading SuiteCRM from ${installed_version} to ${SUITECRM_VERSION}"
  log "This can take several minutes. Do not stop the container."

  touch "${UPGRADING_FILE}"

  wait_for_database
  set_permissions

  mkdir -p "${upgrade_dir}"
  log "Staging upgrade package ${target_name}.zip"
  cp "${package_source}" "${package_destination}"
  chown www-data:www-data "${package_destination}"

  log "Running SuiteCRM upgrade."
  if ! gosu www-data php bin/console suitecrm:app:upgrade \
    --no-interaction \
    -t "${target_name}"; then
    fail "SuiteCRM upgrade failed. ${UPGRADING_FILE} was left in place; inspect the logs and restore from backup if needed."
  fi

  log "Finalizing SuiteCRM upgrade."
  if ! gosu www-data php bin/console suitecrm:app:upgrade-finalize \
    --no-interaction \
    -t "${target_name}" \
    -m "${metadata_merge}"; then
    fail "SuiteCRM upgrade finalization failed. ${UPGRADING_FILE} was left in place; inspect the logs and restore from backup if needed."
  fi

  set_permissions

  printf '%s\n' "${SUITECRM_VERSION}" > "${VERSION_FILE}"
  chown www-data:www-data "${VERSION_FILE}"

  rm -f "${package_destination}"
  rm -rf "${upgrade_dir}/${target_name}-extracted"
  rmdir "${upgrade_dir}" 2>/dev/null || true

  rm -f "${UPGRADING_FILE}"

  log "SuiteCRM successfully upgraded to ${SUITECRM_VERSION}."
}

###############################################################################
# Checks the installed SuiteCRM version against the image version and upgrades
# the installation when it is outdated and automatic upgrades are enabled.
# Globals:
#   SUITECRM_AUTO_UPGRADE
#   SUITECRM_VERSION
#   VERSION_FILE
# Arguments:
#   None
# Outputs:
#   Feedback whether the SuiteCRM version matches or has been upgraded.
###############################################################################
function check_version() {
  [[ -f "${VERSION_FILE}" ]] || fail "Version file missing!"
  local current_version
  current_version="$(cat "${VERSION_FILE}")"

  log "SuiteCRM version: ${current_version}"

  if [[ "${current_version}" == "${SUITECRM_VERSION}" ]]; then
    return 0
  fi

  if version_greater "${current_version}" "${SUITECRM_VERSION}"; then
    fail "Downgrade not supported: installed=${current_version}, image=${SUITECRM_VERSION}."
  fi

  if [[ "${SUITECRM_AUTO_UPGRADE:-false}" != "true" ]]; then
    fail "Version mismatch: installed=${current_version}, image=${SUITECRM_VERSION}. Back up the database and volume, then set SUITECRM_AUTO_UPGRADE=true to upgrade."
  fi

  upgrade_suitecrm "${current_version}"
}

###############################################################################
# Waits until the database is accessible.
# Globals:
#   SUITECRM_DB_HOST
#   SUITECRM_DB_NAME
#   SUITECRM_DB_PASSWORD
#   SUITECRM_DB_PORT
#   SUITECRM_DB_USER
# Arguments:
#   None
# Outputs:
#   The database's availability status.
###############################################################################
function wait_for_database() {
  log "Waiting for database..."

  local attempts=0
  local max_attempts=60
  local dbConnectionScript='
    mysqli_report(MYSQLI_REPORT_ERROR | MYSQLI_REPORT_STRICT);

    try {
      $db = new mysqli(
        getenv("SUITECRM_DB_HOST"),
        getenv("SUITECRM_DB_USER"),
        getenv("SUITECRM_DB_PASSWORD"),
        getenv("SUITECRM_DB_NAME"),
        (int) (getenv("SUITECRM_DB_PORT") ?: 3306)
      );
      $db->close();
    } catch (Throwable $e) {
      exit(1);
    }
  '

  until php -r "$dbConnectionScript"; do
    attempts=$((attempts + 1))

    [[ "${attempts}" -lt "${max_attempts}" ]] || fail "Database connection failed!"
    sleep 5
  done

  log "Database is available"
}

###############################################################################
# Installs SuiteCRM using the CLI installer.
# Globals:
#   APP_DIR
#   INSTALLING_FILE
#   SUITECRM_ADMIN_USER
#   SUITECRM_ADMIN_PASSWORD
#   SUITECRM_AUTO_INSTALL
#   SUITECRM_DEMO_DATA
#   SUITECRM_SITE_URL
#   SUITECRM_DB_HOST
#   SUITECRM_DB_NAME
#   SUITECRM_DB_PORT
#   SUITECRM_DB_USER
#   SUITECRM_DB_PASSWORD
# Arguments:
#   None
# Outputs:
#   The current installation status.
###############################################################################
function install_suitecrm() {
  if [[ -f "${INSTALLING_FILE}" ]]; then
    fail "Previous installation did not complete. Manual inspection required."
  fi

  if is_installed; then
    log "SuiteCRM is already installed."
    return
  fi

  if [[ "${SUITECRM_AUTO_INSTALL:-false}" != "true" ]]; then
    log "Automatic installation disabled."
    log "Use the browser installer."
    return
  fi

  if [[ -e "${APP_DIR}/public/legacy/config.php" ]] || [[ -e "${APP_DIR}/.env.local" ]]; then
    fail "Possible incomplete installation:"
  fi

  require_env SUITECRM_ADMIN_USER
  require_env SUITECRM_ADMIN_PASSWORD
  require_env SUITECRM_SITE_URL
  require_env SUITECRM_DB_HOST
  require_env SUITECRM_DB_NAME
  require_env SUITECRM_DB_USER
  require_env SUITECRM_DB_PASSWORD

  wait_for_database

  touch "${INSTALLING_FILE}"

  log "Running SuiteCRM CLI installer."

  gosu www-data php bin/console suitecrm:app:install \
    --no-interaction \
    -u "${SUITECRM_ADMIN_USER}" \
    -p "${SUITECRM_ADMIN_PASSWORD}" \
    -U "${SUITECRM_DB_USER}" \
    -P "${SUITECRM_DB_PASSWORD}" \
    -H "${SUITECRM_DB_HOST}" \
    -Z "${SUITECRM_DB_PORT:-3306}" \
    -N "${SUITECRM_DB_NAME}" \
    -S "${SUITECRM_SITE_URL}" \
    -d "${SUITECRM_DEMO_DATA:-no}"

  is_installed || fail "Installation could not be verified!"

  set_config_permissions

  rm -f "${INSTALLING_FILE}"

  log "SuiteCRM successfully installed!"
}

###############################################################################
# This is the main part of the script.
###############################################################################
cd "${APP_DIR}"

case "${1:-}" in
    supervisord|/usr/bin/supervisord)

        [ "$(id -u)" = "0" ] \
            || fail "Supervisor startup requires root"

        log "Starting SuiteCRM initialization"

        exec 9>"${LOCK_FILE}"
        flock -x 9

        initialize_files
        check_version
        install_suitecrm

        flock -u 9
        exec 9>&-

        log "Starting Supervisor"

        ;;

    *)
        log "Executing custom command"
        ;;
esac

exec /usr/local/bin/docker-php-entrypoint "$@"
