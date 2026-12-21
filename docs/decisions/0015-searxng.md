# SearXNG as a private Compose stack behind Traefik

## Context

Open WebUI and Hermes can use a self-hosted metasearch engine. SearXNG's [installation docs](https://docs.searxng.org/admin/installation.html) offer three methods: a container, an install script, and a step-by-step install. The host is one Unraid machine, and every other service here is a Docker container routed by Traefik.

The upstream container template runs `core` and `valkey`, publishes a host port, and keeps its config in `./core-config` beside the Compose file. Valkey backs only the limiter, which blocks bots on public instances.

## Options

1. Container from the repo's Compose file, on `traefik-net` only, with the limiter off and no Valkey.
2. The same container with Valkey and the limiter on.
3. The install script or a step-by-step install on the Unraid host.

## Choice

Option 1. `compose_stacks/searxng` runs `docker.io/searxng/searxng` at a dated tag and joins only `traefik-net`. Traefik serves `https://searxng.surajram.online` with a `my-resolver` certificate. No host port is published.

Settings come from `SEARXNG_*` environment variables. `SEARXNG_SECRET` is the only value in the untracked `.env`. The base URL, `limiter: false`, and `public_instance: false` are in the Compose file. The instance is reachable only through the tailnet and LAN name resolution ([0008](0008-dns-to-tailscale-ip.md)), so there are no bots to block. Valkey is left out.

Config lives in `/mnt/user/appdata/searxng/config` and the cache in `/mnt/user/appdata/searxng/data`. The container starts as root and chowns both to its own `searxng` user (`FORCE_OWNERSHIP`).

The image tag is pinned because the docs warn that upgrades can need config changes.

## Consequences

The JSON output format and any other engine or UI setting need `settings.yml`. On first start SearXNG writes a default one into the config directory. Edit it there, then restart. A JSON API for Open WebUI or Hermes also needs a shared Docker network, which is a separate change.

If the instance is ever exposed publicly, add Valkey, set `SEARXNG_LIMITER` to true, and point `valkey.url` at it.

Create the appdata directories and `.env` once, then deploy after the push:

```bash
mkdir -p /mnt/user/appdata/searxng/config /mnt/user/appdata/searxng/data
git -C /mnt/cache/compose/homelab pull --ff-only
cp -n /mnt/cache/compose/homelab/compose_stacks/searxng/.env.example /mnt/cache/compose/homelab/compose_stacks/searxng/.env
# set SEARXNG_SECRET in that .env, for example from: openssl rand -hex 32
docker compose -f /mnt/cache/compose/homelab/compose_stacks/searxng/docker-compose.yml up -d
```

Upgrade by changing the tag, committing, pulling, and running `up -d` again.
