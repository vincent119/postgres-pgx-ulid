# PostgreSQL 18 with pgx_ulid

[繁體中文](README.md)

This project builds a custom PostgreSQL 18 image containing:

- `pgx_ulid`, which provides the `ulid` type and ULID generation functions
- `pgvector`, which provides the `vector` type and vector similarity search
- `pg_cron`, which provides an in-database job scheduler
- `pg_repack`, which reorganizes tables and indexes with reduced locking
- `btree_gist`, which is included in the PostgreSQL contrib packages

The image does not automatically create application schemas, seed data, roles, grants, or tablespaces. A DBA or operator must review and apply those changes separately.

## Requirements

- Docker with a running Docker daemon
- Docker buildx for multi-platform builds

Check the Docker daemon:

```bash
make doctor
```

For Colima:

```bash
colima start
```

For Docker Desktop:

```bash
docker context use desktop-linux
```

## Build the image

The default build uses PostgreSQL 18, `pgrx` 0.17.0, the `master` branch of `pgx_ulid`, and the `v0.8.5` tag of `pgvector`:

```bash
make build
```

The default local image is:

```text
opscenter-postgres:18
```

Build with a specific tag:

```bash
make build TAG=18-20260716
```

The default platform is `linux/amd64`. For ARM64 Kubernetes nodes, run:

```bash
make build TAG=18-20260716 PLATFORM=linux/arm64
```

Print the effective build configuration:

```bash
make print-config
```

For production builds, pin `PGX_ULID_REF` to a verified release tag or commit instead of `master`:

```bash
make build TAG=18-pgx-ulid-0.2.3 PGX_ULID_REF=v0.2.3
```

You can also pin `PGVECTOR_REF`:

```bash
make build TAG=18-pgvector-0.8.5 PGVECTOR_REF=v0.8.5
```

## Push the image

Sign in to Docker Hub:

```bash
make login
```

Build and push an image:

```bash
make build-push TAG=18-20260716 REMOTE_TAG=18-20260716
```

The default remote image name is:

```text
vincent119/postgres:<REMOTE_TAG>
```

Push an existing local image:

```bash
make push LOCAL_IMAGE=opscenter-postgres:18 REMOTE_TAG=18-20260716
```

## Multi-platform builds

Build and push both `linux/amd64` and `linux/arm64` images:

```bash
make buildx-push REMOTE_TAG=18-20260716
```

Build only one platform:

```bash
make buildx-push REMOTE_TAG=18-20260716 PLATFORMS=linux/amd64
```

Multi-platform `pgrx` builds require substantial memory. The default value is `CARGO_BUILD_JOBS=1`. Increase it only when the builder has enough resources:

```bash
make buildx-push REMOTE_TAG=18-20260716 CARGO_BUILD_JOBS=2
```

Building `linux/amd64` through QEMU on Apple Silicon may cause the Rust or C linker to fail because of resource constraints. Use a native amd64 runner or a remote BuildKit builder for production builds:

```bash
make buildx-list
make buildx-push \
  REMOTE_TAG=18-20260716 \
  PLATFORMS=linux/amd64 \
  BUILDX_BUILDER=<builder-name>
```

Inspect the remote image manifest:

```bash
make inspect-remote REMOTE_TAG=18-20260716
```

## Kubernetes configuration

The Deployment or StatefulSet must use the custom image rather than the official `postgres:18` image:

```yaml
image: vincent119/postgres:18-20260716
imagePullPolicy: IfNotPresent
```

Do not overwrite a tag that is already deployed in production. Publish a new tag for each release so that Kubernetes nodes cannot reuse stale image content.

Check the image and digest used by a running Pod:

```bash
kubectl get pod <pod-name> -n <namespace> \
  -o jsonpath='{.spec.containers[0].image}{"\n"}{.status.containerStatuses[0].imageID}{"\n"}'
```

## Enable the extensions

Connect to the target database and run:

```sql
CREATE EXTENSION IF NOT EXISTS pgx_ulid;
CREATE EXTENSION IF NOT EXISTS btree_gist;
CREATE EXTENSION IF NOT EXISTS vector;
```

When installed manually with `cargo pgrx install`, the extension name is `pgx_ulid`. Do not use `CREATE EXTENSION ulid` from older documentation.

Verify the installed extensions:

```sql
SELECT extname
FROM pg_extension
WHERE extname IN ('pgx_ulid', 'btree_gist', 'vector')
ORDER BY extname;
```

## Use ULIDs

Generate a ULID:

```sql
SELECT gen_ulid();
```

Create a table with a ULID primary key:

```sql
CREATE TABLE example (
    id ulid PRIMARY KEY DEFAULT gen_ulid(),
    name text NOT NULL
);
```

`gen_ulid()` is the standard generator exposed by the current `pgx_ulid` extension. Do not use `generate_ulid()` from older verification scripts.

## Use pgvector

Create a table with a vector column:

```sql
CREATE TABLE items (
    id bigserial PRIMARY KEY,
    embedding vector(3) NOT NULL
);
```

Insert vectors:

```sql
INSERT INTO items (embedding)
VALUES ('[1,2,3]'), ('[4,5,6]');
```

Query the nearest rows by L2 distance:

```sql
SELECT *
FROM items
ORDER BY embedding <-> '[3,1,2]'
LIMIT 5;
```

Common distance operators include:

- `<->`: L2 distance
- `<#>`: negative inner product
- `<=>`: cosine distance
- `<+>`: L1 distance

## Use pg_cron

The `postgresql-18-cron` package is preinstalled, but `pg_cron` is not enabled automatically. Add it to `shared_preload_libraries` and restart PostgreSQL before enabling it:

```sql
ALTER SYSTEM SET shared_preload_libraries = 'pgx_ulid,pg_cron';
```

Keep every required library in the same setting when `pg_stat_statements` is also enabled:

```sql
ALTER SYSTEM SET shared_preload_libraries =
    'pgx_ulid,pg_stat_statements,pg_cron';
```

After restarting PostgreSQL, create the extension in one database:

```sql
CREATE EXTENSION IF NOT EXISTS pg_cron;
```

## Use pg_repack

The `postgresql-18-repack` package is preinstalled and provides both the server extension and the CLI. It does not require `shared_preload_libraries`.

Create the extension in each database that requires maintenance:

```sql
CREATE EXTENSION IF NOT EXISTS pg_repack;
```

Check the available CLI version before running it:

```bash
pg_repack --version
```

`pg_repack` generates substantial I/O and WAL traffic. Before running it in production, verify replication lag, available storage, the table primary key or unique index, and the expected workload during maintenance.

### Monotonic ULIDs

Using `gen_monotonic_ulid()` requires preloading `pgx_ulid`:

```sql
ALTER SYSTEM SET shared_preload_libraries =
    'pgx_ulid,pg_stat_statements,pg_cron';
```

Preserve every library already enabled in the environment so this setting does not remove `pg_stat_statements` or `pg_cron`.

Restart PostgreSQL after changing this setting, then verify it:

```sql
SHOW shared_preload_libraries;
SELECT gen_monotonic_ulid();
```

The standard `gen_ulid()` function does not require `shared_preload_libraries`.

## Verification

Run the verification script against the target database:

```bash
psql "$DATABASE_URL" -f verify.sql
```

A successful result confirms that:

- `gen_ulid()` returns a 26-character ULID
- `pgx_ulid` is enabled
- `btree_gist` is enabled

Confirm that the additional operational extensions are available in the image:

```sql
SELECT name, default_version
FROM pg_available_extensions
WHERE name IN ('pg_cron', 'pg_repack')
ORDER BY name;
```

## Database initialization boundary

The image does not create application-specific tablespace directories or execute initialization SQL. A DBA or operator must verify the paths, ownership, and storage capacity before creating tablespaces manually.

Recommended workflow:

1. Confirm the target database, schema, roles, and extensions.
2. Run `verify.sql` and confirm that `gen_ulid()` works.
3. Have a DBA review and apply schema, role, grant, and seed scripts.
4. Never store production passwords in the image, configuration files, or SQL scripts.
5. Record the applied version, execution time, operator, and result.
