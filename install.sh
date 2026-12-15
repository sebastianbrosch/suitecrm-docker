#!/bin/bash

# set the version of the various services.
export VERSION_SUITECRM=8.10.2
export VERSION_MARIADB=11.4

# export all environment variables from external .env file.
# the docker stack deploy command can use these variables for substitution.
if [ -f .env ]; then
  set -a;
  source <(sed -e "s/\r//" .env);
  set +a;
fi

debug() {
  docker stack config -c compose.yaml
}

help() {
  echo "This script installs SuiteCRM with all prerequisites."
  echo ""
  echo "Usage: bash install.sh [options...]"
  echo ""
  echo "The following options are available:"
  printf "%4s, %-10s %-70s\n" "-d" "--debug" "Shows the configuration for the Docker stack."
  printf "%4s, %-10s %-70s\n" "-h" "--help" "Shows this help."
  printf "%4s, %-10s %-70s\n" "-i" "--install" "Installs the SuiteCRM stack with all prerequisites."
  printf "%4s, %-10s %-70s\n" "-v" "--version" "Shows the version of the services."
}

install() {

  # create the network of the proxy.
  docker network inspect traefik-public >/dev/null 2>&1 || docker network create --driver=overlay traefik-public

  # deploy the docker stack.
  docker stack deploy -c compose.yaml suitecrm
}

version() {
  printf "%-15s %-10s\n" "SuiteCRM:" "${VERSION_SUITECRM}"
  printf "%-15s %-10s\n" "MariaDB:" "${VERSION_MARIADB}"
}

if [[ "$#" == "0" ]]; then
  help
else
  while [[ "$#" != "0" ]]; do
    if [[ "$1" == "-h" ]] || [[ "$1" == "--help" ]]; then
      help
    elif [[ "$1" == "-d" ]] || [[ "$1" == "--debug" ]]; then
      debug
    elif [[ "$1" == "-i" ]] || [[ "$1" == "--install" ]]; then
      install
    elif [[ "$1" == "-v" ]] || [[ "$1" == "--version" ]]; then
      version
    fi
    shift
  done
fi
