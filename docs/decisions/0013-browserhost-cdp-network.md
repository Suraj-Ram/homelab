# Browserhost CDP on an internal network

## Context

Browserhost runs a headed Chromium with a noVNC viewer. Hermes attaches to a Chrome DevTools endpoint (`BROWSER_CDP_URL` or `browser.cdp_url`) and then dials the `webSocketDebuggerUrl` from `/json/version`. That URL is remote code execution: a client can drive the browser, read pages, and type into logged-in sessions. The viewer is the same desktop, so a person can use the browser and watch Hermes use it.

`*.surajram.online` already points at the NAS Tailscale address ([0008](0008-dns-to-tailscale-ip.md)). Traefik routes containers on `traefik-net` and does not expose containers by default ([0003](0003-traefik-host-ports.md)). Hermes is one container and has one CDP URL ([0012](0012-hermes-dashboard-traefik.md)). The image is `ghcr.io/suraj-ram/browserhost:latest`, published from the browserhost repo. TODO: pin a version after testing. The NAS already logs into GHCR ([0010](0010-ghcr-docker-login.md)).

## Options

1. One egress network per instance, with socat listening on every interface. Each extra network keeps other instances off that interface, and the instance still shares `browser-cdp` with them.
2. One shared `browser-egress` network, with socat bound to the container's address on `browser-cdp`. Hermes resolves the instance name on `browser-cdp` and reaches port 9223. A connection to the egress address on that port is refused.
3. A separate proxy container on `browser-cdp` for each instance, with Chromium only on `browser-egress` and a Unix socket between them. A page open in Chromium then has no route to any CDP port.

## Choice

Option 2.

`browser-cdp` is one internal network. Docker chooses its subnet. It is shared by Hermes and every browser container. `browser-egress` is one normal bridge, shared by the browser containers, and is how Chromium reaches the web. Compose attaches `browser-egress` first so that network holds the default route. Socat listens on `127.0.0.1:9223` and on the address that is not on that route, and forwards both to Chromium on `127.0.0.1:9222`. A container with one address listens on every interface. The viewer container is on `traefik-net` only and shares the X11 socket volume with its browser container. Neither 9223 nor 6080 is published on the host.

Socat copies bytes and does not rewrite the body. Chrome 156 writes `webSocketDebuggerUrl` from the request `Host` when that host is an IP address or `localhost`, so a client that fetched `http://127.0.0.1:9223/json/version` is told `ws://127.0.0.1:9223/devtools/browser/<id>`. A hostname is rejected with HTTP 500 and `Host header is specified and is not an IP address or localhost.` `http://browserhost-<n>:9223/json/version` hits that rejection. Hermes has to use the browser container's address on `browser-cdp`.

Each instance is a compose project `browserhost-<n>` started from `compose_stacks/browserhost/instances/<n>.env`. The browser container's name on `browser-cdp` is `browserhost-<n>`. The viewer host is derived as `browser-${INSTANCE}.surajram.online`. That router redirects `/` to noVNC. Basic auth on the router is later. The wildcard DNS record already covers the name.

`BROWSER_CDP_URL` on the Hermes service defaults to `http://browserhost-1:9223`. That env var wins over `browser.cdp_url` in appdata `config.yaml`. Other instances stay watchable at their own hostnames. Point the variable at another instance to change which browser Hermes drives. One Hermes process has one CDP URL.

Option 3 was skipped. Sibling browser containers remain on `browser-cdp`, so one instance can open another's CDP port. The proxy container would close that path. It is a later change if a compromised page must be unable to reach CDP.

## Consequences

Create the networks once. `compose_stacks/browserhost/up.sh` does this and then starts every instance file:

```bash
docker network create --internal browser-cdp
docker network create browser-egress
```

`up.sh` refuses to continue when `browser-cdp` already exists without `--internal`. Each browser is about 2 GB plus 2 GB of `/dev/shm` on a 16 GB host. Instance 1 is the checked-in instance. Another instance is a new file in `instances/` and a pull.

Push `ghcr.io/suraj-ram/browserhost:latest` before the NAS pull. Then, from the pulled checkout:

```bash
git -C /mnt/cache/compose/homelab pull --ff-only
/mnt/cache/compose/homelab/compose_stacks/browserhost/up.sh
docker compose -f /mnt/cache/compose/homelab/compose_stacks/hermes-agent/docker-compose.yml up -d
```

Hermes joins `browser-cdp` on that recreate. Nothing listens on a host port for CDP or noVNC. Tailscale ACLs on ports 80 and 443 are the gate for the viewer. Basic auth on that router is later. Do not publish the viewer through a router WAN port-forward.

Traefik's `websecure` read timeout is 180s. An idle noVNC session can be cut there; the viewer URL sets `reconnect=1`. Leave the entrypoint timeout as it is unless that reconnect gets in the way.

Profiles live in `/mnt/user/appdata/browserhost/<n>/profile` and survive recreate. The X11 socket is a compose volume for that project and does not survive as a desktop session: Chromium comes back on the same profile.
