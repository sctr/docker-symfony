# Docker Symfony

Production-ready Docker images for PHP/Symfony applications with PHP-FPM + Caddy or FrankenPHP.

## Available Images

Pull from GitHub Container Registry:

```bash
docker pull ghcr.io/sctr/docker-symfony:{tag}
```

### Active Images (Multi-arch: AMD64 + ARM64)

| Tag | Base | Description |
|-----|------|-------------|
| `8.6` | Debian + PHP-FPM + Caddy | PHP 8.6 with Caddy reverse proxy, without protobuf (see below) |
| `8.6-frankenphp` | FrankenPHP | PHP 8.6 with FrankenPHP (single binary), without protobuf (see below) |
| `8.6-www` | FrankenPHP + Custom Caddy | PHP 8.6 FrankenPHP with Caddy modules (ratelimit, redis, jwt), without protobuf (see below) |
| `8.5` | Debian + PHP-FPM + Caddy | PHP 8.5 with Caddy reverse proxy |
| `8.5-frankenphp` | FrankenPHP | PHP 8.5 with FrankenPHP (single binary) |
| `8.5-www` | FrankenPHP + Custom Caddy | PHP 8.5 FrankenPHP with Caddy modules (ratelimit, redis, jwt) |
| `8.4` | Debian + PHP-FPM + Caddy | PHP 8.4 with Caddy reverse proxy |

Architecture-specific tags are also available: `8.4-amd64`, `8.4-arm64`, etc.

### Legacy Images (Manual builds only)

| Tag | Base | Description |
|-----|------|-------------|
| `8.4-frankenphp` | FrankenPHP | PHP 8.4 with FrankenPHP |
| `8.3` | Alpine + PHP-FPM + Caddy | PHP 8.3 (Alpine-based) |
| `8.3-frankenphp` | FrankenPHP | PHP 8.3 with FrankenPHP |
| `8.2` | Alpine + PHP-FPM + Caddy | PHP 8.2 (Alpine-based) |
| `8.2-debian` | Debian + PHP-FPM + Caddy | PHP 8.2 (Debian-based) |

## Features

- **Web Servers:** Caddy with custom modules (rate limiting, Redis storage, JWT auth) or FrankenPHP
- **Process Management:** Supervisor for multi-process orchestration
- **Image Processing:** ImageMagick 7, libvips 8.19, jpegoptim, optipng, pngquant, gifsicle, webp
- **PHP Extensions:** amqp, apcu, bcmath, gd, imagick, intl, mongodb, opcache, pdo_mysql, pdo_pgsql, redis, uuid, and more

## Usage

```dockerfile
FROM ghcr.io/sctr/docker-symfony:8.5

WORKDIR /app
COPY . .
RUN composer install --no-dev --optimize-autoloader
```

Default ports: 80 (HTTP), 9001 (configurable via `PORT` env)

### PHP 8.5 production builds

Install Composer dependencies in the downstream application image, as above.
The `8.5-www` and `8.5-frankenphp` entrypoints no longer install dependencies by default. For development
set `INSTALL_COMPOSER_DEPS=1` to restore installation when `vendor/` is empty.

All three PHP 8.5 images retain Git for Composer source installs, the upstream PHP build tools
for downstream extension builds, and their existing PHP extensions. Removing files
inherited from a base image does not reclaim its layers; removing that toolchain or
the original FrankenPHP binary requires a different runtime base.

`8.5` and `8.5-frankenphp` build libvips 8.19.0 in a separate `debian:trixie-slim` stage
(`scripts/build-libvips.sh`), so it compiles in parallel with the PHP extensions and stays
cached when only the PHP base image changes. The final image copies `/usr/local` from that
stage and installs only the runtime packages the stage recorded. The 8.6 and legacy
variants still use `scripts/install-libvips.sh`.

OPcache timestamp validation remains enabled for applications that update files in
place. Immutable production deployments can add `opcache.validate_timestamps=0`
to an application INI file, provided they restart the container on every code change.
Set file descriptor limits at deployment time (for example, Docker's
`--ulimit nofile=16384:16384`); a Dockerfile `RUN ulimit` does not persist them.

CI validates pull requests without publishing images. Master builds publish images
and a registry build cache per variant and architecture (`buildcache-<variant>-<arch>`),
including builder stages. Same-repo pull requests write their own cache
(`buildcache-pr-<number>-<variant>-<arch>`), which the master build after the merge
also reads, so it doesn't recompile the PR's changes. Fork PRs only read the cache, and
PR caches older than 14 days are pruned. To run the image smoke checks locally:

```bash
sh scripts/test-image.sh docker-symfony:8.5 8.5
sh scripts/test-image.sh docker-symfony:8.5-www 8.5-www
sh scripts/test-image.sh docker-symfony:8.5-frankenphp 8.5-frankenphp
```

### PHP 8.6 images

The 8.6 images use PHP 8.6.1; bump `PHP_VERSION` in the three 8.6 Dockerfiles to follow new
releases.

They mirror the 8.5 images (same ini files, entrypoints and Caddy modules), except:

- **Extensions:** PHP 8.6 removed internal C APIs (`XtOffsetOf()`, `zval_dtor()`, `INI_STR/INT/FLT`,
  `zval_is_true()`, the `php_verror()` `param` argument), and several PECL extensions have no
  8.6-compatible release yet. Until they do:
  - `igbinary` and `imagick` are built from pinned upstream commits listed in `EXTENSIONS`;
  - `redis` (PECL 6.4.0, which supports PHP 8.6) is installed in its own step with
    `--unsupported-extensions=force`, because `install-php-extensions` doesn't list PHP 8.6 for it
    yet. It runs after `EXTENSIONS`, so it's built with igbinary, lzf, zstd and lz4 support;
  - **`protobuf` is not included**: no protobuf release compiles on PHP 8.6 yet (the fix is on
    protobuf's main branch, expected in 5.38.0). (`grpc` is not
    included either; it was also removed from the 8.5 images.)

  Switch back to the PECL releases, and restore `protobuf`, once
  releases support 8.6.

- **Extension installer:** the 8.6 images use
  [mlocati/install-php-extensions](https://github.com/mlocati/install-php-extensions), the PHP
  rewrite of `docker-php-extension-installer`, pinned with `INSTALL_PHP_EXTENSIONS_VERSION`. The
  official PHP 8.6 images no longer ship PEAR, which the old installer needs for PECL extensions
  (and pear.php.net stopped serving its installer in December 2026); the new one downloads and
  builds PECL extensions without PEAR. `8.6-frankenphp` and `8.6-www` replace the
  `docker-php-extension-installer` bundled in the FrankenPHP base image. Pinned GitHub sources in
  `EXTENSIONS` use its `gh:vendor/repo@ref` syntax.

- **`mbstring` is in `EXTENSIONS`:** the official PHP 8.6 images no longer compile it in
  ([docker-library/php#1654](https://github.com/docker-library/php/pull/1654)). It keeps the
  Oniguruma regex functions (`mb_ereg*`, `mb_split`), which PHP 8.6 deprecates.

- `8.6-frankenphp` and `8.6-www` are built like their 8.5 counterparts, on the official
  `dunglas/frankenphp:${FRANKENPHP_VERSION}-php${PHP_VERSION}-trixie` images (FrankenPHP 1.14.0 is the
  first release with PHP 8.6 images). `8.6-www` rebuilds the binary on the matching `-builder-` image
  with xcaddy to add the jwt, ratelimit and redis storage modules. `8.6-frankenphp` builds libvips in
  its own stage, like `8.5-frankenphp`.
- The webp command-line tools (`cwebp`, `dwebp`, `gif2webp`, `img2webp`, `webpinfo`, `webpmux`) are
  unpacked from Debian's `webp` package without installing it: the package depends on OpenGL
  only for its `vwebp` viewer, which pulls in about 200 MB of Mesa and LLVM libraries. `vwebp` is
  not included.

```bash
sh scripts/test-image.sh docker-symfony:8.6 8.6
sh scripts/test-image.sh docker-symfony:8.6-www 8.6-www
sh scripts/test-image.sh docker-symfony:8.6-frankenphp 8.6-frankenphp
```

## Useful Links

- https://github.com/mvorisek/image-php/tree/master
- https://github.com/dunglas/frankenphp
