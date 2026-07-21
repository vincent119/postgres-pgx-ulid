# PostgreSQL 18 與 pgx_ulid

[English](README.en.md)

此專案建立自訂 PostgreSQL 18 image，內含：

- `pgx_ulid`：提供 `ulid` 型別與 ULID 產生函式
- `pgvector`：提供 `vector` 型別與向量相似度搜尋
- `pg_cron`：提供 PostgreSQL 內部排程功能
- `pg_repack`：降低長時間鎖定的資料表與索引重整工具
- `btree_gist`：由 PostgreSQL contrib 套件提供，可直接建立

此 image 不會自動建立資料庫 schema、seed、role、grant 或 tablespace。這些項目仍須由 DBA 或維運人員審核後執行。

## 建置需求

- Docker，並已啟動 Docker daemon
- 使用多架構建置時需要 Docker buildx

檢查 Docker daemon：

```bash
make doctor
```

若使用 Colima：

```bash
colima start
```

若使用 Docker Desktop：

```bash
docker context use desktop-linux
```

## 建置 image

預設建置 PostgreSQL 18、`pgrx` 0.17.0，並從 `pgx_ulid` 的 `master` branch 與 `pgvector` 的 `v0.8.5` tag 取得原始碼：

```bash
make build
```

預設產生：

```text
opscenter-postgres:18
```

指定 tag：

```bash
make build TAG=18-20260716
```

預設平台為 `linux/amd64`。若 Kubernetes node 使用 ARM64：

```bash
make build TAG=18-20260716 PLATFORM=linux/arm64
```

可用以下指令查看完整建置設定：

```bash
make print-config
```

正式環境建議將 `PGX_ULID_REF` 指定為已驗證的 release tag 或 commit，避免 `master` 更新造成不可重現的建置：

```bash
make build TAG=18-pgx-ulid-0.2.3 PGX_ULID_REF=v0.2.3
```

也可指定 `PGVECTOR_REF`，例如：

```bash
make build TAG=18-pgvector-0.8.5 PGVECTOR_REF=v0.8.5
```

## 推送 image

登入 Docker Hub：

```bash
make login
```

建置並推送：

```bash
make build-push TAG=18-20260716 REMOTE_TAG=18-20260716
```

遠端 image 名稱預設為：

```text
vincent119/postgres:<REMOTE_TAG>
```

若要推送既有本機 image：

```bash
make push LOCAL_IMAGE=opscenter-postgres:18 REMOTE_TAG=18-20260716
```

## 多架構建置

直接建置並推送 `linux/amd64` 與 `linux/arm64`：

```bash
make buildx-push REMOTE_TAG=18-20260716
```

只建置單一平台：

```bash
make buildx-push REMOTE_TAG=18-20260716 PLATFORMS=linux/amd64
```

`pgrx` 在多架構模擬環境中需要較多記憶體，預設 `CARGO_BUILD_JOBS=1`。資源足夠時可提高併發數：

```bash
make buildx-push REMOTE_TAG=18-20260716 CARGO_BUILD_JOBS=2
```

Apple Silicon 透過 QEMU 建置 `linux/amd64` 時，Rust 或 C linker 可能因資源不足失敗。正式建置建議使用原生 amd64 runner 或遠端 BuildKit builder：

```bash
make buildx-list
make buildx-push \
  REMOTE_TAG=18-20260716 \
  PLATFORMS=linux/amd64 \
  BUILDX_BUILDER=<builder-name>
```

檢查遠端 image manifest：

```bash
make inspect-remote REMOTE_TAG=18-20260716
```

## Kubernetes 設定

Deployment 或 StatefulSet 必須使用此專案建立的 image，而不是官方 `postgres:18`：

```yaml
image: vincent119/postgres:18-20260716
imagePullPolicy: IfNotPresent
```

不可覆蓋正式環境已使用的 tag。每次發布應使用新 tag，確保 Kubernetes node 不會沿用舊 image 快取。

確認 Pod 實際使用的 image 與 digest：

```bash
kubectl get pod <pod-name> -n <namespace> \
  -o jsonpath='{.spec.containers[0].image}{"\n"}{.status.containerStatuses[0].imageID}{"\n"}'
```

## 啟用 extension

連線至目標資料庫後執行：

```sql
CREATE EXTENSION IF NOT EXISTS pgx_ulid;
CREATE EXTENSION IF NOT EXISTS btree_gist;
CREATE EXTENSION IF NOT EXISTS vector;
```

手動透過 `cargo pgrx install` 安裝時，extension 名稱為 `pgx_ulid`。不要使用舊文件中的 `CREATE EXTENSION ulid`。

確認 extension：

```sql
SELECT extname
FROM pg_extension
WHERE extname IN ('pgx_ulid', 'btree_gist', 'vector')
ORDER BY extname;
```

## 使用 ULID

產生 ULID：

```sql
SELECT gen_ulid();
```

建立以 ULID 為主鍵的資料表：

```sql
CREATE TABLE example (
    id ulid PRIMARY KEY DEFAULT gen_ulid(),
    name text NOT NULL
);
```

`gen_ulid()` 是目前 `pgx_ulid` 提供的一般產生函式。不要使用舊版驗證內容中的 `generate_ulid()`。

## 使用 pgvector

建立向量欄位：

```sql
CREATE TABLE items (
    id bigserial PRIMARY KEY,
    embedding vector(3) NOT NULL
);
```

寫入向量：

```sql
INSERT INTO items (embedding)
VALUES ('[1,2,3]'), ('[4,5,6]');
```

依 L2 距離查詢最接近的資料：

```sql
SELECT *
FROM items
ORDER BY embedding <-> '[3,1,2]'
LIMIT 5;
```

常用距離運算子包含：

- `<->`：L2 距離
- `<#>`：inner product 的負值
- `<=>`：cosine distance
- `<+>`：L1 距離

## 使用 pg_cron

`pg_cron` 已透過 `postgresql-18-cron` 套件預先安裝，但不會自動啟用。使用前必須將它加入 `shared_preload_libraries`，並重新啟動 PostgreSQL：

```sql
ALTER SYSTEM SET shared_preload_libraries = 'pgx_ulid,pg_cron';
```

如果也使用 `pg_stat_statements`，必須在同一設定中保留所有 library：

```sql
ALTER SYSTEM SET shared_preload_libraries =
    'pgx_ulid,pg_stat_statements,pg_cron';
```

重新啟動後，在一個 database 中建立 extension：

```sql
CREATE EXTENSION IF NOT EXISTS pg_cron;
```

## 使用 pg_repack

`pg_repack` 已透過 `postgresql-18-repack` 套件預先安裝，包含 server extension 與 CLI。它不需要加入 `shared_preload_libraries`。

在需要維護的 database 中建立 extension：

```sql
CREATE EXTENSION IF NOT EXISTS pg_repack;
```

執行前應先確認可用版本：

```bash
pg_repack --version
```

`pg_repack` 會產生大量 I/O 與 WAL。正式環境必須先確認 replication lag、可用空間、table primary key 或 unique index，以及維護期間的負載。

### Monotonic ULID

若要使用 `gen_monotonic_ulid()`，必須預先載入 `pgx_ulid`：

```sql
ALTER SYSTEM SET shared_preload_libraries =
    'pgx_ulid,pg_stat_statements,pg_cron';
```

設定時必須保留環境中其他已啟用的 library，避免覆蓋 `pg_stat_statements` 或 `pg_cron`。

此設定需要重新啟動 PostgreSQL：

```sql
SHOW shared_preload_libraries;
SELECT gen_monotonic_ulid();
```

一般的 `gen_ulid()` 不需要設定 `shared_preload_libraries`。

## 驗證

對目標資料庫執行：

```bash
psql "$DATABASE_URL" -f verify.sql
```

成功時應顯示：

- `gen_ulid()` 回傳 26 字元 ULID
- 已啟用 `pgx_ulid`
- 已啟用 `btree_gist`

確認 image 已預先安裝額外的維運 extension：

```sql
SELECT name, default_version
FROM pg_available_extensions
WHERE name IN ('pg_cron', 'pg_repack')
ORDER BY name;
```

## 資料庫初始化邊界

此 image 不會建立專案專屬 tablespace 目錄或執行初始化 SQL。若需要 tablespace，應由 DBA 或維運人員確認路徑、owner 與儲存空間後手動建立。

建議流程：

1. 確認目標 database、schema、role 與 extension。
2. 執行 `verify.sql`，確認 `gen_ulid()` 可用。
3. 由 DBA 審核並執行 schema、role、grant 與 seed SQL。
4. 不得在 image、設定檔或 SQL 中寫入正式環境密碼。
5. 紀錄執行版本、時間、操作者與結果。
