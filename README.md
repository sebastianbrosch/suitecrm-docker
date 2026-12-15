# SuiteCRM for Docker

An unofficial Docker image for SuiteCRM.

## Build

Build the image from the `src` directory (the Dockerfile lives there):

```bash
docker build --build-arg BUILD_DATE="$(date -u +'%Y-%m-%dT%H:%M:%SZ')" -t local/suitecrm:8.10.2 src
```

## Configuration

Create the deployment environment file from the template and adjust it:

```bash
cp .env.example .env
```

At minimum, set `SUITECRM_SITE_URL`, `SUITECRM_ADMIN_USER`,
`SUITECRM_ADMIN_PASSWORD`, `DB_PASSWORD` and `DB_ROOT_PASSWORD`.

## Deploy

Docker Swarm must be initialized and the image must be built before deploying:

```bash
docker swarm init                 # only once
./install.sh --install
```

The stack is named `crm`, so the application volumes are `crm_suitecrm` and
`crm_database`.

## Upgrade

The entrypoint only upgrades when `SUITECRM_AUTO_UPGRADE=true` is set. Before
upgrading, **back up the database and the SuiteCRM volume**.

1. Back up the database and the `crm_suitecrm` volume.
2. Check the supported upgrade path and the compatibility matrix for the target
   version.
3. Build the new image (see [Build](#build)).
4. Update the version in install.sh file.
5. Set `SUITECRM_AUTO_UPGRADE=true` in `.env`.
6. Deploy with `./install.sh --install`.
7. Verify the logs show the upgrade and finalization steps completing, then set
   `SUITECRM_AUTO_UPGRADE=false` again and redeploy.

The upgrade runs before Apache, cron and the Messenger worker start. If an
upgrade fails, `.docker-upgrading` is left in the application volume and the
container refuses to retry automatically; restore the backup, remove the marker
after inspection, and try again.

Downgrades are not supported. Deploying an older image against an existing
volume fails with an explicit error.
