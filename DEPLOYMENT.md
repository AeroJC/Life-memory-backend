# Backend build and database release

Use Node 24 LTS (see .nvmrc). Run npm ci from this backend directory to install the exact versions from package-lock.json. In particular, do not use a globally installed Prisma CLI.

    npm ci
    npm run build
    npm run typecheck
    npm test

The Docker image also runs on Node 24 and keeps the lockfile-pinned Prisma CLI, so a release can run npm run db:migrate as a separate pre-deploy step. It is not run automatically on startup. Configure the platform readiness probe at GET /api/health; it returns 503 if PostgreSQL is unavailable.

## Fresh database

Set DATABASE_URL to the intended database in the release environment, then run npm run db:migrate. Configure the server with the intended runtime variables and verify /api/health before sending traffic.

## Existing database

Back up first and rehearse on a restored copy. Run npm run db:status and compare the existing database to the checked-in migrations. If the database was originally created with Prisma db push, already contains compatible 0_baseline objects, and has no Prisma migration ledger, explicitly mark only that baseline applied before deploying:

    npm exec --offline -- prisma migrate resolve --applied 0_baseline
    npm run db:migrate

Do not mark a baseline applied to a fresh or incompatible database. Resolve unexpected schema differences first. Do not rely on prisma db push to advance a production schema.
