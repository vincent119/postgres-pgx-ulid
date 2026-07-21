# syntax=docker/dockerfile:1.7

ARG PG_MAJOR=18
ARG PGRX_VERSION=0.17.0
ARG PGX_ULID_REPO=https://github.com/pksunkara/pgx_ulid.git
ARG PGX_ULID_REF=master
ARG PGVECTOR_REPO=https://github.com/pgvector/pgvector.git
ARG PGVECTOR_REF=v0.8.5
ARG CARGO_BUILD_JOBS=1

FROM postgres:${PG_MAJOR}-bookworm AS pgx-ulid-builder

ARG PG_MAJOR
ARG PGRX_VERSION
ARG PGX_ULID_REPO
ARG PGX_ULID_REF
ARG CARGO_BUILD_JOBS

USER root

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential \
        ca-certificates \
        clang \
        curl \
        git \
        libclang-dev \
        pkg-config \
        postgresql-server-dev-${PG_MAJOR} \
    && rm -rf /var/lib/apt/lists/*

ENV CARGO_HOME=/usr/local/cargo
ENV RUSTUP_HOME=/usr/local/rustup
ENV CARGO_BUILD_JOBS=${CARGO_BUILD_JOBS}
ENV PATH=/usr/local/cargo/bin:${PATH}

RUN curl -fsSL https://sh.rustup.rs \
    | sh -s -- -y --profile minimal

RUN cargo install cargo-pgrx --version "${PGRX_VERSION}" --locked

RUN cargo pgrx init --pg${PG_MAJOR} /usr/lib/postgresql/${PG_MAJOR}/bin/pg_config

RUN git clone --depth=1 --branch "${PGX_ULID_REF}" "${PGX_ULID_REPO}" /tmp/pgx_ulid

WORKDIR /tmp/pgx_ulid

RUN cargo pgrx install --release --pg-config /usr/lib/postgresql/${PG_MAJOR}/bin/pg_config

FROM postgres:${PG_MAJOR}-bookworm AS pgvector-builder

ARG PG_MAJOR
ARG PGVECTOR_REPO
ARG PGVECTOR_REF

USER root

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential \
        ca-certificates \
        git \
        postgresql-server-dev-${PG_MAJOR} \
    && rm -rf /var/lib/apt/lists/*

RUN git clone --depth=1 --branch "${PGVECTOR_REF}" "${PGVECTOR_REPO}" /tmp/pgvector

WORKDIR /tmp/pgvector

RUN make \
    && make install

FROM postgres:${PG_MAJOR}-bookworm AS runtime

ARG PG_MAJOR

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        postgresql-${PG_MAJOR}-cron \
        postgresql-${PG_MAJOR}-repack \
    && rm -rf /var/lib/apt/lists/*

COPY --from=pgx-ulid-builder /usr/share/postgresql/${PG_MAJOR}/extension/*ulid* /usr/share/postgresql/${PG_MAJOR}/extension/
COPY --from=pgx-ulid-builder /usr/lib/postgresql/${PG_MAJOR}/lib/*ulid* /usr/lib/postgresql/${PG_MAJOR}/lib/
COPY --from=pgvector-builder /usr/share/postgresql/${PG_MAJOR}/extension/vector* /usr/share/postgresql/${PG_MAJOR}/extension/
COPY --from=pgvector-builder /usr/lib/postgresql/${PG_MAJOR}/lib/vector.so /usr/lib/postgresql/${PG_MAJOR}/lib/
COPY --from=pgvector-builder /usr/lib/postgresql/${PG_MAJOR}/lib/bitcode/vector* /usr/lib/postgresql/${PG_MAJOR}/lib/bitcode/
