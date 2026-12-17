#!/usr/bin/env bash

set -euo pipefail

VERSION="${1:?SuiteCRM version required}"

docker build \
  --build-arg SUITECRM_VERSION="${VERSION}" \
  --build-arg BUILD_DATE="$(date -u +'%Y-%m-%dT%H:%M:%SZ')" \
  --tag "local/suitecrm:${VERSION}" \
  src
