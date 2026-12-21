#!/bin/sh
# Install PEAR (and so the pecl command) from a pinned commit of the PEAR project's
# pear/pearweb_phars repository.
#
# The PHP 8.6 base images no longer ship PEAR. install-php-extensions then downloads
# https://pear.php.net/install-pear-nozlib.phar, which pear.php.net stopped serving in
# December 2026 (it returns an empty text/html page). install-php-extensions skips its own
# PEAR install when pecl is already on the PATH, so run this before it. The installer is
# verified by its SHA-256 and run with the same options install-php-extensions uses.
#
# Usage: install-pear.sh <pearweb_phars commit> <sha256 of install-pear-nozlib.phar>
set -eux

PEAR_PHARS_REF="$1"
PEAR_INSTALLER_SHA256="$2"

if command -v pecl > /dev/null; then
    pecl version
    exit 0
fi

phar="$(mktemp)"
curl -fsSL -o "$phar" "https://raw.githubusercontent.com/pear/pearweb_phars/${PEAR_PHARS_REF}/install-pear-nozlib.phar"
echo "${PEAR_INSTALLER_SHA256}  ${phar}" | sha256sum -c -

prefix="$(php-config --prefix)"
php -n -dshort_open_tag=0 -dopen_basedir= -derror_reporting=1803 -dmemory_limit=-1 "$phar" -d "$prefix/lib/php" -b "$prefix/bin"
rm -f "$phar"

pecl version
