# Hermes gateway Webapp in place of the deprecated Web Dashboard

## Context

Upgrading `compose_stacks/hermes-agent` from `v2026.9.24` to `v1.0.8` surfaced a deprecation notice on the standalone Web Dashboard (`HERMES_DASHBOARD=1`, port `9119`). Since `v1.0.0`, the legacy dashboard is slated for removal in favor of the gateway's built-in **Webapp** (Hermes Desktop served in the browser by the gateway process itself, default port `9120`).

With `HERMES_DASHBOARD=1`, the container ran the dashboard as a separate s6-supervised process beside the gateway. Traefik already routes `https://hermes.surajram.online` to container port `9119` on `traefik-net` ([0012](0012-hermes-dashboard-traefik.md)), and the container healthcheck probes `127.0.0.1:9119/api/health` and `/api/status`.

In Docker, `hermes gateway migrate --backends --apply` exits `6` without making changes because the dashboard slot is declared by the Compose environment rather than a host service unit.

## Options

1. Keep the legacy `HERMES_DASHBOARD=1` dashboard on port `9119` until upstream removes it.
2. Run both side-by-side: keep `HERMES_DASHBOARD=1` on `9119` and add a second Traefik route for the Webapp on `9120`.
3. Retire `HERMES_DASHBOARD=1` and bind the gateway's Webapp to `0.0.0.0:9119` with `webapp.public_url: https://hermes.surajram.online` in appdata `config.yaml`.

## Choice

Option 3.

In `/mnt/user/appdata/hermes/config.yaml` (via `hermes config set`):

- `webapp.enabled: true`
- `webapp.host: 0.0.0.0`
- `webapp.port: 9119`
- `webapp.public_url: https://hermes.surajram.online`

In `compose_stacks/hermes-agent/docker-compose.yml`:

- Removed `HERMES_DASHBOARD: "1"` and `HERMES_DASHBOARD_PUBLIC_URL`.
- Kept `HERMES_DASHBOARD_BASIC_AUTH_USERNAME`, `HERMES_DASHBOARD_BASIC_AUTH_PASSWORD`, and `HERMES_DASHBOARD_BASIC_AUTH_SECRET`, which the Webapp reuses for non-loopback sign-in.
- Kept the existing Traefik router (`https://hermes.surajram.online` → `9119`) and container healthcheck unchanged.

## Consequences

- `https://hermes.surajram.online` serves the gateway's Webapp instead of the deprecated Web Dashboard, with no extra port or Traefik route to maintain.
- Every chat runs inside the single gateway process, shared with the CLI, messaging channels, Hermes Desktop, and Hermes Mobile.
- The Webapp does not read `HERMES_DASHBOARD_PUBLIC_URL`; `webapp.public_url` lives in `/mnt/user/appdata/hermes/config.yaml`. A fresh appdata directory needs those four `webapp.*` keys set again before recreating the container.
- The legacy dashboard pages are no longer served at `https://hermes.surajram.online`. Existing browser sessions sign in once more using the same basic-auth credentials.

Commands executed on the NAS to migrate and verify:

```bash
docker exec hermes hermes config set webapp.enabled true
docker exec hermes hermes config set webapp.host 0.0.0.0
docker exec hermes hermes config set webapp.port 9119
docker exec hermes hermes config set webapp.public_url https://hermes.surajram.online

git -C /mnt/cache/compose/homelab pull --ff-only
docker compose -f /mnt/cache/compose/homelab/compose_stacks/hermes-agent/docker-compose.yml up -d

docker exec hermes hermes webapp --status
```
