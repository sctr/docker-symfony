ARG CADDY_VERSION=2.11
ARG FRANKENPHP_VERSION=1.14.3
ARG PHP_VERSION=8.5.14

FROM caddy:${CADDY_VERSION}-builder AS caddy-builder

# -----------------------------------------------------
# FrankenPHP Build
# -----------------------------------------------------
FROM dunglas/frankenphp:${FRANKENPHP_VERSION}-builder-php${PHP_VERSION}-trixie AS builder

ARG FRANKENPHP_VERSION

# Copy xcaddy from caddy builder
COPY --from=caddy-builder /usr/bin/xcaddy /usr/bin/xcaddy

# Build FrankenPHP with custom Caddy modules
RUN CGO_ENABLED=1 \
    XCADDY_SETCAP=1 \
    XCADDY_GO_BUILD_FLAGS="-ldflags='-w -s' -tags=nobadger,nomysql,nopgx" \
    CGO_CFLAGS=$(php-config --includes) \
    CGO_LDFLAGS="$(php-config --ldflags) $(php-config --libs)" \
    xcaddy build \
    --output /usr/local/bin/frankenphp \
    --with github.com/dunglas/frankenphp@v${FRANKENPHP_VERSION}=./ \
    --with github.com/dunglas/frankenphp/caddy@v${FRANKENPHP_VERSION}=./caddy/ \
    --with github.com/dunglas/caddy-cbrotli@v1.0.1 \
    #caddy-jwt 1.5.0
    --with github.com/ggicci/caddy-jwt@0498af71d3348ea563103d6c9afb24f67b072020 \
    --with github.com/mholt/caddy-ratelimit@v0.1.0 \
    --with github.com/pberkel/caddy-storage-redis@v1.9.0

# -----------------------------------------------------
# FrankenPHP
#------------------------------------------------------
FROM dunglas/frankenphp:${FRANKENPHP_VERSION}-php${PHP_VERSION}-trixie

ARG PORT=9001

ENV PORT=$PORT SERVER_NAME=":80, :$PORT"
ENV COMPOSER_ALLOW_SUPERUSER=1 COMPOSER_NO_INTERACTION=1 COMPOSER_CACHE_DIR="/tmp"
ENV PHP_INI_SCAN_DIR=":$PHP_INI_DIR/app.conf.d"

ENV EXTENSIONS="amqp-2.3.0 apcu-5.2.0 ast bcmath exif gd gettext gmp igbinary imagick-3.8.2 intl opcache pcntl redis-6.4.0 mongodb sockets sysvmsg sysvsem sysvshm uuid xsl zip protobuf opentelemetry zstd-0.20.0 symfony/php-ext-deepclone@v0.8.14"

WORKDIR /app

RUN apt-get update && apt-get install -y --no-install-recommends \
        git \
        acl \
        file \
        gettext \
        procps \
        supervisor \
        unzip \
        zip \
        imagemagick \
        webp \
        gifsicle \
        jpegoptim \
        optipng \
        pngquant \
        libnss3-tools \
	&& rm -rf /var/lib/apt/lists/*

# Install PHP extensions
RUN set -eux; install-php-extensions $EXTENSIONS

# Keep frequently changing binaries and startup code after dependency installation.
COPY --from=builder /usr/local/bin/frankenphp /usr/local/bin/frankenphp
COPY --from=composer/composer:2-bin /composer /usr/bin/composer
COPY --link --chmod=755 ./8.5-www/docker-entrypoint.sh /usr/local/bin/docker-entrypoint

ENTRYPOINT ["docker-entrypoint"]

# Copying manifest files to host
COPY ./8.5-www/manifest /

# Copy Imagemagick policy
RUN mv /etc/ImageMagick-7/IM7-policy.xml /etc/ImageMagick-7/policy.xml
