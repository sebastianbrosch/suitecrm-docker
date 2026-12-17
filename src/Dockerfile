FROM php:8.4-apache@sha256:db8dc42d99cf6e968d1c0279d5d06f3aa505841e0b20eca41ef91965d90dc60c

ARG BUILD_DATE
ARG SUITECRM_VERSION
ARG SUITECRM_SHA256
ARG PHP_EXT_INSTALLER_VERSION=2.13.4

ENV SUITECRM_VERSION=${SUITECRM_VERSION} \
    SUITECRM_AUTO_INSTALL=false \
    SUITECRM_AUTO_UPGRADE=false \
    SUITECRM_UPGRADE_METADATA_MERGE=keep \
    SUITECRM_DEMO_DATA=no \
    TZ=Europe/Berlin

# PHP Extension Installer
ADD --chmod=0755 https://github.com/mlocati/docker-php-extension-installer/releases/download/${PHP_EXT_INSTALLER_VERSION}/install-php-extensions /usr/local/bin/

# PHP Extensions
RUN install-php-extensions \
    gd \
    imap \
    intl \
    ldap \
    mysqli \
    pdo_mysql \
    soap \
    zip \
    mbstring \
    curl \
    xml \
    opcache \
    pcntl

# System Packages
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        unzip \
        curl \
        cron \
        supervisor \
        gosu \
        util-linux \
        tzdata \
    && rm -rf /var/lib/apt/lists/*

# Timezone
RUN ln -snf /usr/share/zoneinfo/${TZ} /etc/localtime \
    && echo "${TZ}" > /etc/timezone

# Apache Modules
RUN a2enmod rewrite headers expires

# Configuration
COPY conf/apache.conf /etc/apache2/sites-available/000-default.conf
COPY conf/php.ini /usr/local/etc/php/conf.d/suitecrm.ini
COPY conf/supervisord.conf /etc/supervisor/supervisord.conf

# SuiteCRM Package
ADD --checksum=sha256:${SUITECRM_SHA256} \
    https://github.com/SuiteCRM/SuiteCRM-Core/releases/download/v${SUITECRM_VERSION}/SuiteCRM-${SUITECRM_VERSION}.zip \
    /opt/suitecrm-package/SuiteCRM-${SUITECRM_VERSION}.zip

# Keep the package for in-place upgrades. The entrypoint stages it into the
# application's tmp/package/upgrade directory when a version change is detected.
RUN mkdir -p /opt/suitecrm \
    && unzip -q /opt/suitecrm-package/SuiteCRM-${SUITECRM_VERSION}.zip \
        -d /opt/suitecrm \
    && test -f /opt/suitecrm/bin/console \
    && test -f /opt/suitecrm/public/index.php

# adds the crontab file to the directory for system-wide crontab files.
# also make sure that the owner and permissions are set correctly.
COPY conf/cron /etc/cron.d/suitecrm
RUN chmod 0644 /etc/cron.d/suitecrm && chown root:root /etc/cron.d/suitecrm

# Scripts
COPY --chmod=0755 scripts/entrypoint.sh /usr/local/bin/suitecrm-entrypoint
COPY --chmod=0755 scripts/healthcheck.sh /usr/local/bin/suitecrm-healthcheck
COPY --chmod=0755 scripts/suitecrm-ready.sh /usr/local/bin/suitecrm-ready
COPY --chmod=0755 scripts/suitecrm-worker.sh /usr/local/bin/suitecrm-worker

WORKDIR /var/www/html

VOLUME ["/var/www/html"]

EXPOSE 80

STOPSIGNAL SIGTERM

HEALTHCHECK --interval=30s --timeout=10s --start-period=120s --retries=3 \
    CMD ["/usr/local/bin/suitecrm-healthcheck"]

LABEL org.opencontainers.image.authors="Sebastian Brosch <code@sebastianbrosch.de>" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.description="Unofficial Docker image for SuiteCRM" \
      org.opencontainers.image.licenses="GPL-3.0-only" \
      org.opencontainers.image.source="https://github.com/sebastianbrosch/suitecrm-docker" \
      org.opencontainers.image.title="SuiteCRM" \
      org.opencontainers.image.url="https://github.com/sebastianbrosch/suitecrm-docker" \
      org.opencontainers.image.version="${SUITECRM_VERSION}"

ENTRYPOINT ["/usr/local/bin/suitecrm-entrypoint"]

CMD ["/usr/bin/supervisord", "-n", "-c", "/etc/supervisor/supervisord.conf"]
