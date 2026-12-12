#!/bin/bash
#
# SuiteCRM 8 uses the Symfony Messenger to run background tasks in a separate
# process. Without this Messenger Worker, asynchronous tasks (manual
# migrations, bulk exports) remain unprocessed with the status "Pending".
#
# This script starts the Messenger Worker. The process is monitored by
# Supervisor and automatically restarted if it terminates or is aborted.
#
# @see https://docs.suitecrm.com/8.x/admin/async-tasks/messenger-setup/
set -e

printf '[Messenger] Waiting for SuiteCRM installation.\n'

until /usr/local/bin/suitecrm-ready; do
  sleep 10
done

printf '[Messenger] Starting the Symfony Messenger.\n'

exec php /var/www/html/bin/console messenger:consume \
  internal-async \
  --time-limit=3600 \
  --memory-limit=256M
