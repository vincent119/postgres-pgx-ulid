# PostgreSQL Image 與 DB 初始化

## 定位

本目錄只提供公用 PostgreSQL image 與驗證 SQL。正式 schema、seed、role、grant 與 tablespace 仍由 DBA 或維運人員手動審核後執行，不由 image、API container 或 Kubernetes Job 自動執行。

## Image

建置：

```bash
make -C deployments/postgres build
```

若 Docker daemon 無法連線，先確認目前 Docker context：

```bash
docker context ls
```

使用 Colima 時：

```bash
colima start
```

使用 Docker Desktop 時：

```bash
docker context use desktop-linux
```

可先檢查 daemon：

```bash
make -C deployments/postgres doctor
```

覆寫 image tag 範例：

```bash
make -C deployments/postgres build TAG=18-20260716
```

預設 build platform 為 `linux/amd64`，避免在 Apple Silicon 本機 build 後推成只有 `linux/arm64` 的 image。若 Kubernetes node 是 ARM64，可明確覆寫：

```bash
make -C deployments/postgres build TAG=18-20260716 PLATFORM=linux/arm64
```

登入 Docker Hub：

```bash
make -C deployments/postgres login
```

推送到 Docker Hub：

```bash
make -C deployments/postgres push REMOTE_TAG=tagname
```

若要把既有本機 image 重新標記後推送：

```bash
make -C deployments/postgres push LOCAL_IMAGE=opscenter-postgres:18 REMOTE_TAG=tagname
```

建置後推送：

```bash
make -C deployments/postgres build-push TAG=18-20260716 REMOTE_TAG=18-20260716
```

直接使用 buildx 建置並推送多架構 image：

```bash
make -C deployments/postgres buildx-push REMOTE_TAG=18-20260716
```

預設 `PLATFORMS` 為 `linux/amd64,linux/arm64`。若只要單一平台，可明確覆寫：

```bash
make -C deployments/postgres buildx-push REMOTE_TAG=18-20260716 PLATFORMS=linux/amd64
```

`pgrx` 編譯在 multi-arch buildx 下記憶體用量較高，預設 `CARGO_BUILD_JOBS=1`。若 builder 資源足夠，可提高併發：

```bash
make -C deployments/postgres buildx-push REMOTE_TAG=18-20260716 CARGO_BUILD_JOBS=2
```

Apple Silicon 本機透過 QEMU 模擬 `linux/amd64` 編譯 Rust / C toolchain 時，可能出現 linker `SIGSEGV` 或記憶體不足。正式推送建議使用原生 amd64 builder、遠端 BuildKit builder 或 CI runner：

```bash
make -C deployments/postgres buildx-list
make -C deployments/postgres buildx-push REMOTE_TAG=18-20260716 PLATFORMS=linux/amd64 BUILDX_BUILDER=<builder-name>
```

檢查遠端 image manifest：

```bash
make -C deployments/postgres inspect-remote REMOTE_TAG=18-20260716
```

推送前會把本機 image 重新標記為：

```text
vincent119/postgres:<REMOTE_TAG>
```

等效 Docker 指令：

```bash
docker build \
  --platform linux/amd64 \
  --build-arg PG_MAJOR=18 \
  --build-arg PGRX_VERSION=0.17.0 \
  --build-arg PGX_ULID_REF=master \
  --build-arg CARGO_BUILD_JOBS=1 \
  -t opscenter-postgres:18 \
  deployments/postgres
```

## 初次初始化邊界

PostgreSQL image 不會自動建立 Opscenter tablespace 目錄，也不提供專案專屬初始化腳本。需要 in-cluster PostgreSQL tablespace 時，由 DBA 或維運人員確認目標資料目錄與 owner 後手動建立。

目錄規劃：

```text
/var/lib/postgresql/data/tablespaces/opscenter
/var/lib/postgresql/data/tablespaces/opscenter_temp
```

## 手動 schema 流程

1. DBA 或維運人員確認目標 DB、schema、role 與 extension。
2. 先確認 `generate_ulid()` 可用。
3. 依序審核並執行 `opscenter-server/sql/*.sql`。
4. `0008_database_roles_and_grants.sql` 必須獨立審核，且正式密碼不得使用 placeholder。
5. 紀錄已執行 SQL 版本、執行時間、操作者與結果。

驗證範例：

```bash
psql "$DATABASE_URL" -f deployments/postgres/verify.sql
```
