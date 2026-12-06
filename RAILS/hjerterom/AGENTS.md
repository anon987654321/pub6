# Hjerterom

Food-rescue Rails app. `README.md` owns the product scope, the stack and the
shared engine path.

## Provenance

Restored on 2026-11-13 from `anon987654321/pub4` commit
`c11f9e7d91258044658e1320c3030a1d51f9fd5d` (2026-07-12), the complete parent
tree immediately before the app was removed. The later production retirement
is recorded in `RAILS/apps.yml` and
`MASTER/data/recovery/legacy_manifest.yml`.

## Pub5 integration

Shared routes, authentication and concerns must resolve from the
`pub5-shared` engine; do not recreate a second shared implementation here.
Migrations stay app-owned.

## Operational boundary

This tree is archived and is not a production deploy target. The vm23 service,
user and home, rc.d entry, environment file, relayd route, certificate and DNS
records were removed on 2026-08-12. Do not add Hjerterom to the active app
inventory, deploy helpers, health checks or routing until an operator has
approved a separate capacity, database, credentials and deployment plan.

The production database was not restored. Its historical backup is recorded at
`/var/backups/pub4/hjerterom-20260812` on vm23. This repository contains schema
and seed source, not the production SQLite data.

Historical Docker/Kamal files, GitHub Actions workflows and credential
artifacts are intentionally excluded. Do not restore secrets to Git. No
deployment or live-service claim follows from restoring this source tree.
