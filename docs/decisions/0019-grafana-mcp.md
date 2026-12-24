# Grafana MCP as a Compose stack behind Traefik

## Context

`Grafana-MCP` is currently running as an Unraid Docker Manager container (`grafana/mcp-grafana:latest`) on the default `bridge` network, publishing host port `1024->8000/tcp`, using the legacy SSE transport, and serving with no caller authentication (which logs a `SECURITY` error on startup and is slated to become a startup error in a future release).

`*.surajram.online` resolves to the NAS Tailscale address ([0008](0008-dns-to-tailscale-ip.md)). Traefik routes Compose services on `traefik-net` using Docker labels and issues TLS certificates via Cloudflare DNS-01 (`my-resolver`).

## Options

1. Leave the Unraid Docker Manager container on `bridge:1024` and add a Traefik file-provider route in `compose_stacks/traefik/dynamic/routes.yml`.
2. Move `mcp-grafana` into a repo-managed Compose stack (`compose_stacks/grafana-mcp/`) on `traefik-net` only, routed by Traefik Docker labels with no published host port, using `streamable-http` and relying on Tailscale ACLs instead of `MCP_GRAFANA_SERVER_TOKEN`.

## Choice

Option 2.

- `compose_stacks/grafana-mcp/docker-compose.yml` runs `grafana/mcp-grafana:2.10.0` (pinned release tag) on `traefik-net` with no host port.
- Traefik exposes `https://grafana-mcp.surajram.online` via Docker labels (`my-resolver`).
- Transport is `--transport=streamable-http` (endpoint `/mcp`) instead of legacy SSE.
- `--allowed-hosts` is set to `grafana-mcp.surajram.online,localhost:8000,127.0.0.1:8000` so DNS-rebinding `Host` header validation stays active behind Traefik (which forwards the original `Host` header by default).
- `GRAFANA_URL` points to `http://10.0.0.51:3003` because Grafana itself is still an Unraid-managed container on the default bridge.
- `GRAFANA_SERVICE_ACCOUNT_TOKEN` lives in the untracked `compose_stacks/grafana-mcp/.env`. Caller authentication (`MCP_GRAFANA_SERVER_TOKEN`) is intentionally left unset so tailnet clients can connect without a bearer token.

## Consequences

Remove the existing Unraid Docker Manager `Grafana-MCP` container and template before deploying so it does not stay running on `:1024` or get recreated on reboot.

MCP clients connect to `https://grafana-mcp.surajram.online/mcp` with no auth header. Direct `http://10.0.0.51:1024/sse` access stops once the Unraid container is removed.

The hostname is covered by the existing wildcard DNS record and is not proxied by Cloudflare. Tailscale ACLs on ports 80 and 443 are the sole gate for invoking Grafana MCP tools. Because `MCP_GRAFANA_SERVER_TOKEN` is unset on a non-loopback listener, `mcp-grafana` logs a `SECURITY` error at startup; upstream notes this will become a startup error in a future major release (safe while pinned to `2.10.0`, revisit on major upgrades).

When Grafana moves into a repo-managed Compose stack on a shared network, update `GRAFANA_URL` to the internal service address.
