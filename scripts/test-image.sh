#!/bin/sh
# Usage: sh scripts/test-image.sh IMAGE 8.5|8.5-www|8.5-frankenphp|8.6|8.6-www|8.6-frankenphp
set -eu

docker run --rm --network none --read-only "$1" php -v

docker run --rm --network none --read-only --tmpfs /tmp:exec --entrypoint sh "$1" -eu -c '
    php -r '\''
        // redis is built separately on PHP 8.6 (scripts/install-phpredis.sh).
        foreach ([...explode(" ", getenv("EXTENSIONS")), "redis"] as $extension) {
            // GitHub sources: "vendor/php-ext-name@ref" or "vendor/php-name@ref" loads as "name";
            // PECL version pins: "name-1.2.3" loads as "name".
            $extension = preg_replace("~^.*/(php-ext-|php-)?|@.*$|-[0-9][^/]*$~", "", $extension);
            if (!extension_loaded($extension === "opcache" ? "Zend OPcache" : $extension)) {
                throw new RuntimeException("Missing extension: " . $extension);
            }
        }
        if (ini_get("opcache.enable_file_override") !== "1") {
            throw new RuntimeException("OPcache file override is disabled");
        }
        $image = new Imagick();
        $image->newImage(8, 8, "white");
        $image->setImageFormat("png");
        $image->writeImage("/tmp/imagick.png");
    '\''
    composer --version
    # Image optimization tools (webp tools are unpacked without the webp package on 8.6).
    for tool in jpegoptim optipng pngquant gifsicle cwebp dwebp gif2webp img2webp webpinfo webpmux; do
        command -v "$tool" > /dev/null
    done
    cwebp -quiet /tmp/imagick.png -o /tmp/cwebp.webp
    dwebp -quiet /tmp/cwebp.webp -o /tmp/dwebp.png
    case "$1" in
        *-www) variant=www ;;
        *-frankenphp) variant=frankenphp ;;
        *) variant=fpm ;;
    esac
    if [ "$variant" != www ]; then
        test "$(dpkg-query -W -f '\''${db:Status-Status}'\'' libvips-dev 2>/dev/null || true)" != installed
        vips --version
        vips black /tmp/test.v 8 8
        for format in png jpg webp tiff; do
            vips copy /tmp/test.v "/tmp/test.$format"
            vipsheader "/tmp/test.$format"
        done
    fi
    if [ "$variant" = fpm ]; then
        php-fpm -t
        caddy list-modules | grep -q http.encoders.br
    else
        frankenphp list-modules > /tmp/modules
        modules="frankenphp http.encoders.br"
        if [ "$variant" = www ]; then
            modules="$modules http.authentication.providers.jwt http.handlers.rate_limit caddy.storage.redis"
        fi
        for module in $modules; do
            grep -qx "$module" /tmp/modules
        done
        getcap /usr/local/bin/frankenphp | grep -q cap_net_bind_service

        # Exercise startup with no network and stub only the external commands.
        mkdir -p /tmp/bin /tmp/app
        printf "#!/bin/sh\necho installed > /tmp/composer-called\n" > /tmp/bin/composer
        printf "#!/bin/sh\nexit 0\n" > /tmp/bin/docker-php-entrypoint
        chmod +x /tmp/bin/*
        export PATH="/tmp/bin:$PATH"
        cd /tmp/app
        unset INSTALL_COMPOSER_DEPS
        docker-entrypoint php -v
        test ! -e /tmp/composer-called
        INSTALL_COMPOSER_DEPS=1 docker-entrypoint php -v
        test -e /tmp/composer-called
        rm /tmp/composer-called
        mkdir vendor
        touch vendor/autoload.php
        INSTALL_COMPOSER_DEPS=1 docker-entrypoint php -v
        test ! -e /tmp/composer-called
        rm vendor/autoload.php
        printf "#!/bin/sh\nexit 42\n" > /tmp/bin/composer
        status=0
        INSTALL_COMPOSER_DEPS=1 docker-entrypoint php -v || status=$?
        test "$status" -eq 42
    fi
' sh "$2"
