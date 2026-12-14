# CADDY_VERSION set by build.sh based on .tool-versions file
ARG CADDY_VERSION=0
FROM public.ecr.aws/docker/library/caddy:${CADDY_VERSION}-builder-alpine AS builder

WORKDIR /usr/src/redir

COPY go.mod go.sum ./
RUN go mod download

COPY . .
RUN go build -v -o /usr/bin/mirage ./cmd/mirage

ARG CADDY_VERSION=0
FROM public.ecr.aws/docker/library/caddy:${CADDY_VERSION}-alpine

COPY --from=builder /usr/bin/mirage /usr/bin/mirage

# The base image ships a stock caddy binary we never run (CMD runs mirage).
# Its Go dependencies lag ours and show up in vulnerability scans, so delete
# it. Don't put a symlink back at this path: scanners skip symlinks and keep
# reporting the old binary from the base layer. Use mirage for any caddy
# subcommand; it is a full Caddy build.
RUN rm /usr/bin/caddy

LABEL com.datadoghq.ad.check_names='["openmetrics"]'
LABEL com.datadoghq.ad.init_configs='[{}]'
LABEL com.datadoghq.ad.instances='[{"openmetrics_endpoint": "http://%%host%%:6000/metrics","namespace":"caddy","metrics":["caddy_http_.*"]}]'
LABEL com.datadoghq.ad.logs='[{"source": "caddy"}]'

HEALTHCHECK --interval=30s --timeout=5s --retries=3 \
  CMD wget -q --tries=1 --spider http://127.0.0.1/.ping || exit 1

# Upgrade alpine packages (useful for security fixes)
RUN apk upgrade --no-cache

# Copy mirage config and html
COPY Caddyfile /etc/caddy/Caddyfile
COPY assets/html/ /srv

CMD ["mirage", "run", "--config", "/etc/caddy/Caddyfile", "--adapter", "caddyfile"]

# Build identity -> Datadog version (D10 bare suffix, e.g. 2026-07-31-42).
# Passed by build-candidate as --build-arg VERSION; "dev" for local builds.
# Kept last on purpose: nothing in the build reads it, so a new build number
# invalidates no earlier layer.
ARG VERSION="dev"
ENV DD_VERSION=${VERSION}
