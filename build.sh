#!/usr/bin/env bash

set -euo pipefail

VERSION="${1:?SuiteCRM version required}"
SHA256="${2:?SuiteCRM checksum required}"

docker build \
  --build-arg SUITECRM_VERSION="${VERSION}" \
  --build-arg SUITECRM_SHA256="${SHA256}" \
  --build-arg BUILD_DATE="$(date -u +'%Y-%m-%dT%H:%M:%SZ')" \
  --tag "local/suitecrm:${VERSION}" \
  src
