#!/bin/bash
#
# This script determines the current status of SuiteCRM and checks whether all
# processes of the SuiteCRM instance are running and whether SuiteCRM itself is
# accessible.
#
# This script is used in a Docker health check and may therefore only return
# the following status codes:
#
# - 0: the container is healthy and ready for use
# - 1: the container isn't working correctly
#
# @see https://docs.docker.com/reference/dockerfile/#healthcheck

set -e

# Supervisor is used to monitor processes for SuiteCRM.
# all important processes are checked to see if they are running.
if ! supervisorctl status apache cron messenger >/dev/null; then
  echo "healthcheck: supervisor processes are not all running" >&2
  exit 1
fi

# check whether the SuiteCRM web interface is accessible.
# reachability should be checked without using a proxy.
if ! curl --fail --silent --show-error --noproxy '*' --max-time 5 \
  --output /dev/null http://127.0.0.1/; then
  echo "healthcheck: SuiteCRM web interface is not reachable" >&2
  exit 1
fi

exit 0
