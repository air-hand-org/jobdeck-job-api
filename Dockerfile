# syntax=docker/dockerfile:1

FROM ghcr.io/jdx/mise:2026.10.15-debian AS build
WORKDIR /src
ENV GOPATH=/go \
    GOTOOLCHAIN=local \
    GOWORK=off \
    MISE_NO_ENV=1 \
    MISE_TRUSTED_CONFIG_PATHS=/src

COPY mise.toml ./
RUN mise install && mise reshim

COPY go.mod go.sum ./
RUN --mount=type=cache,target=/go/pkg/mod,id=jobdeck-go-mod \
    --mount=type=cache,target=/root/.cache/go-build,id=jobdeck-go-build \
    go mod download

COPY cmd ./cmd
COPY db ./db
COPY internal ./internal
RUN --mount=type=cache,target=/go/pkg/mod,id=jobdeck-go-mod \
    --mount=type=cache,target=/root/.cache/go-build,id=jobdeck-go-build \
    CGO_ENABLED=0 go build -trimpath -ldflags='-s -w' -o /out/job-api ./cmd/server
RUN --mount=type=cache,target=/go/pkg/mod,id=jobdeck-go-mod \
    --mount=type=cache,target=/root/.cache/go-build,id=jobdeck-go-build \
    CGO_ENABLED=0 go build -trimpath -ldflags='-s -w' -o /out/job-api-migrator ./cmd/migrator
RUN --mount=type=cache,target=/go/pkg/mod,id=jobdeck-go-mod \
    --mount=type=cache,target=/root/.cache/go-build,id=jobdeck-go-build \
    CGO_ENABLED=0 go build -trimpath -ldflags='-s -w' -o /out/job-api-entrypoint ./cmd/entrypoint

FROM gcr.io/distroless/base-debian12:nonroot AS migrator
COPY --from=build /out/job-api-migrator /job-api-migrator
COPY LICENSE /LICENSE
COPY third_party/licenses/linux-amd64 /third_party
USER nonroot:nonroot
ENTRYPOINT ["/job-api-migrator"]

FROM gcr.io/distroless/base-debian12:nonroot AS app
COPY --from=build /out/job-api /job-api
COPY LICENSE /LICENSE
COPY third_party/licenses/linux-amd64 /third_party
USER nonroot:nonroot
ENTRYPOINT ["/job-api"]

FROM gcr.io/distroless/base-debian12:nonroot AS job-api
COPY --from=build /out/job-api /job-api
COPY --from=build /out/job-api-migrator /job-api-migrator
COPY --from=build /out/job-api-entrypoint /job-api-entrypoint
COPY LICENSE /LICENSE
COPY third_party/licenses/linux-amd64 /third_party
USER nonroot:nonroot
ENTRYPOINT ["/job-api-entrypoint"]
