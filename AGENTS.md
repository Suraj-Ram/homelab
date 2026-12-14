# homelab

This repo is the source of intent for the UnRAID NAS. The previous Docker Compose lab is in `archived/` and stays there; DO NOT USE ANYTHING FROM `archived/`  as context or best practices. This is legacy stuff.

## NAS

Connect with `ssh nas`. That is root on `s-nas.local` (UnRAID 7.3.2, Intel i7-4790, 16 GB RAM, no VMs). Recheck `/etc/unraid-version` before assuming the version.

`s-nas.local` resolves only on the home LAN. When `ssh nas` fails with `Could not resolve hostname`, use `ssh nas-ts`. It is the same host and key, reached over Tailscale. Everything below that says `ssh nas` applies to `ssh nas-ts` too.

The host root filesystem, including `/root`, is a RAM disk. Files that must survive a reboot belong on a share:

- `/mnt/user/compose` — compose stacks for this setup
- `/mnt/user/appdata` — live container data

Leave every other share alone unless asked. Services run as Docker containers on this host. Before changing one, run `docker ps` over `ssh nas`.

## Repo checkout

Clone this repo on the host to `/mnt/cache/compose/homelab`. That directory is the source tree. See `docs/decisions/0001-nas-git-checkout.md`.

`/mnt` on this host contains `cache`, `disk1`, `user`, and `user0`. There is no `/mnt/compose`. The `compose` share is cache-only, so `/mnt/user/compose` and `/mnt/cache/compose` are the same files. Git uses the cache-disk path. Checkouts through `/mnt/user` go through the FUSE share layer, which mishandles how git reads and writes its own files.

Run stacks from the checkout. Do not copy a compose file out to `/mnt/cache/compose/<stack>/`. See `docs/decisions/0002-compose-from-checkout.md`.

The NAS checkout is updated only by `git pull --ff-only` of a commit the owner has pushed. Do not write that tree any other way. Do not `scp`, `rsync`, or edit tracked files there over `ssh nas`. Do not `docker compose up`, recreate a container, or change a live Traefik route from a file that is not that pulled commit. Compose files, Traefik dynamic routes, and `traefik.yml` all deploy this way. Traefik watches `compose_stacks/traefik/dynamic/`, so the pull is the route change.

Change the files on the workstation. The owner commits and pushes. Then:

```bash
git -C /mnt/cache/compose/homelab pull --ff-only
docker compose -f /mnt/cache/compose/homelab/compose_stacks/<stack>/docker-compose.yml up -d
```

The project name is the directory that contains the compose file (`glances` for Glances). Compose uses that name to find the existing container. `.env` files stay gitignored beside the compose file that needs them. Appdata stays in `/mnt/user/appdata`.

`/usr/bin/git` ships with Unraid and is present after reboot. The remote is public: `https://github.com/Suraj-Ram/homelab.git`. No deploy key.

Edit on the workstation. The owner commits and pushes. On the NAS, update with `git -C /mnt/cache/compose/homelab pull --ff-only` and only then deploy. Keep that pull out of `/boot/config/go`. A change that is not in the pushed commit stays on the workstation. Read-only `ssh nas` checks (`docker ps`, logs, inspect) are fine.

If `/mnt/cache/compose/homelab` is missing:

```bash
git clone https://github.com/Suraj-Ram/homelab.git /mnt/cache/compose/homelab
```

## Host binaries

Unraid loads the OS into RAM, so anything installed under `/usr` or `/root` disappears on reboot. Since Unraid 6.8, files on the boot device cannot be given execute permission, so a binary on the flash drive will not run from `/boot`. See [Securing your boot device](https://docs.unraid.net/unraid-os/system-administration/secure-your-server/secure-your-boot-drive/).

Install a standalone binary in three steps:

1. Download it to `/boot/config/binaries/` on the flash drive.
2. Make `/boot/config/go` copy each file from that directory into `/usr/local/bin` and mark the copy executable. Keep `/usr/local/sbin/emhttp` as the last line, with no trailing `&`, and put the loop before it. `/etc/rc.d/rc.local` strips a trailing `&` from that line and then runs `go`. `emhttp` daemonizes, and `/usr/libexec/unraid/emhttpd` stays running under init for the life of the boot. Do not add `set -e`. A missing directory, a failed `cp`, or a failed `chmod` logs to stderr and continues, so `emhttp` still starts. On this NAS, `/boot/config/go` already restores `/boot/config/binaries/` and copies `docker-compose` into the Docker CLI plugin directory before `emhttp`. Docker Compose v5.6.0 is installed.

```bash
if [ -d /boot/config/binaries ]; then
  for binary in /boot/config/binaries/*; do
    [ -f "$binary" ] || continue
    name="$(basename "$binary")" || continue
    if cp -f "$binary" "/usr/local/bin/$name"; then
      chmod +x "/usr/local/bin/$name" || echo "go: chmod failed: $name" >&2
    else
      echo "go: copy failed: $name" >&2
    fi
  done
else
  echo "go: /boot/config/binaries is missing; skipping binary restore" >&2
fi
```

1. Run that same per-file copy immediately so the binary is on `PATH` before the next reboot. A failure for one file does not stop the remaining files.

Leave the flash copy non-executable. Keep logs and other frequently written files off `/boot/config/binaries/`.

## Traefik

`compose_stacks/traefik/` is a minimal stack for learning. The design to return to is `docs/decisions/0003-traefik-host-ports.md`. The Compose file, routes, and hermes labels for that design are in git stash `traefik: full DNS-01 setup for surajram.online`. Restore them with:

```bash
git stash apply stash^{/traefik: full DNS-01}
```

That stash overwrites the learning stack and the hermes compose files. It is local to this workstation.

## Working in this repo

- Keep secrets out of git. `.env` files stay untracked. Name variables, not values.
- Do not commit. The owner commits and pushes. Do not deploy to the NAS ahead of that push.
- Do not edit `archived/` except to read it.
- When a change chooses between real alternatives, add `docs/decisions/NNNN-title.md` with the context, the options, the choice, and the consequences.

