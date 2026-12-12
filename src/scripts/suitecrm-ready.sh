#!/bin/bash
#
# This script checks whether SuiteCRM is ready for use. This is the case if
# the configuration files are available and the installation is locked. The
# installation is locked once it has been completed to prevent it from being
# reinstalled.

set -e

# check the configuration files are available.
test -s "/var/www/html/.env.local" || exit 1
test -s "/var/www/html/public/legacy/config.php" || exit 1

# check the installation is locked in configuration.
exec php <<'END'
<?php
require '/var/www/html/public/legacy/config.php';
exit(empty($sugar_config['installer_locked']) ? 1 : 0);
END
