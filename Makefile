DOCKER ?= docker

IMAGE ?= opscenter-postgres
TAG ?= 18
LOCAL_IMAGE ?= $(IMAGE):$(TAG)
REMOTE_IMAGE ?= vincent119/postgres
REMOTE_TAG ?= $(TAG)
PLATFORM ?= linux/amd64
PLATFORMS ?= linux/amd64,linux/arm64
BUILDX_BUILDER ?=
BUILDX_BUILDER_ARG := $(if $(BUILDX_BUILDER),--builder $(BUILDX_BUILDER),)

PG_MAJOR ?= 18
PGRX_VERSION ?= 0.17.0
PGX_ULID_REPO ?= https://github.com/pksunkara/pgx_ulid.git
PGX_ULID_REF ?= master
PGVECTOR_REPO ?= https://github.com/pgvector/pgvector.git
PGVECTOR_REF ?= v0.8.5
CARGO_BUILD_JOBS ?= 1

.PHONY: build build-push buildx-list buildx-push check-buildx check-docker doctor inspect-remote login push print-config

build: check-docker
	$(DOCKER) build \
		--platform $(PLATFORM) \
		--build-arg PG_MAJOR=$(PG_MAJOR) \
		--build-arg PGRX_VERSION=$(PGRX_VERSION) \
		--build-arg PGX_ULID_REPO=$(PGX_ULID_REPO) \
		--build-arg PGX_ULID_REF=$(PGX_ULID_REF) \
		--build-arg PGVECTOR_REPO=$(PGVECTOR_REPO) \
		--build-arg PGVECTOR_REF=$(PGVECTOR_REF) \
		--build-arg CARGO_BUILD_JOBS=$(CARGO_BUILD_JOBS) \
		-t $(IMAGE):$(TAG) \
		.

build-push: build push

buildx-push: check-docker check-buildx
	$(DOCKER) buildx build \
		$(BUILDX_BUILDER_ARG) \
		--platform $(PLATFORMS) \
		--build-arg PG_MAJOR=$(PG_MAJOR) \
		--build-arg PGRX_VERSION=$(PGRX_VERSION) \
		--build-arg PGX_ULID_REPO=$(PGX_ULID_REPO) \
		--build-arg PGX_ULID_REF=$(PGX_ULID_REF) \
		--build-arg PGVECTOR_REPO=$(PGVECTOR_REPO) \
		--build-arg PGVECTOR_REF=$(PGVECTOR_REF) \
		--build-arg CARGO_BUILD_JOBS=$(CARGO_BUILD_JOBS) \
		-t $(REMOTE_IMAGE):$(REMOTE_TAG) \
		--push \
		.

buildx-list: check-docker check-buildx
	$(DOCKER) buildx ls

check-buildx:
	@$(DOCKER) buildx version >/dev/null 2>&1 || ( \
		printf '%s\n' 'Docker buildx 無法使用。'; \
		printf '%s\n' '請確認 Docker 版本支援 buildx，或改用 make build 後再 make push。'; \
		exit 1; \
	)

check-docker:
	@$(DOCKER) info >/dev/null 2>&1 || ( \
		printf '%s\n' 'Docker daemon 無法連線。'; \
		printf '%s\n' '若使用 Colima，請先執行：colima start'; \
		printf '%s\n' '若使用 Docker Desktop，請先啟動 Docker Desktop，並視需要執行：docker context use desktop-linux'; \
		printf '%s\n' '目前 context 可用以下指令查看：docker context ls'; \
		exit 1; \
	)

doctor: check-docker
	@printf '%s\n' 'Docker daemon 可連線。'

login: check-docker
	$(DOCKER) login

push: check-docker
	$(DOCKER) tag $(LOCAL_IMAGE) $(REMOTE_IMAGE):$(REMOTE_TAG)
	$(DOCKER) push $(REMOTE_IMAGE):$(REMOTE_TAG)

inspect-remote: check-docker check-buildx
	$(DOCKER) buildx imagetools inspect $(REMOTE_IMAGE):$(REMOTE_TAG)

print-config:
	@printf 'IMAGE=%s\n' '$(IMAGE)'
	@printf 'TAG=%s\n' '$(TAG)'
	@printf 'LOCAL_IMAGE=%s\n' '$(LOCAL_IMAGE)'
	@printf 'REMOTE_IMAGE=%s\n' '$(REMOTE_IMAGE)'
	@printf 'REMOTE_TAG=%s\n' '$(REMOTE_TAG)'
	@printf 'PLATFORM=%s\n' '$(PLATFORM)'
	@printf 'PLATFORMS=%s\n' '$(PLATFORMS)'
	@printf 'BUILDX_BUILDER=%s\n' '$(BUILDX_BUILDER)'
	@printf 'PG_MAJOR=%s\n' '$(PG_MAJOR)'
	@printf 'PGRX_VERSION=%s\n' '$(PGRX_VERSION)'
	@printf 'PGX_ULID_REPO=%s\n' '$(PGX_ULID_REPO)'
	@printf 'PGX_ULID_REF=%s\n' '$(PGX_ULID_REF)'
	@printf 'PGVECTOR_REPO=%s\n' '$(PGVECTOR_REPO)'
	@printf 'PGVECTOR_REF=%s\n' '$(PGVECTOR_REF)'
	@printf 'CARGO_BUILD_JOBS=%s\n' '$(CARGO_BUILD_JOBS)'
