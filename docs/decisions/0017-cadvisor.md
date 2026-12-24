# cAdvisor scraped directly by Prometheus

## Context

Prometheus on this NAS has host metrics from the Unraid node_exporter plugin on `10.0.0.51:9100`. It has nothing per container. The kernel log shows Chromium killed at a 2 GiB container memory limit, and no metric recorded which container that was.

Docker here uses cgroup v2 and the `btrfs` storage driver. Prometheus and Grafana are Unraid-managed containers on the default bridge, so they do not resolve names on `otel-observability-net`. Unraid's nginx uses port 8080 on the host.

## Options

1. cAdvisor as a Compose stack with a port on the LAN address, scraped by the existing Prometheus.
2. cAdvisor on `otel-observability-net` with no published port, scraped by the OpenTelemetry collector and remote-written to Prometheus.

## Choice

Option 1. `compose_stacks/cadvisor` runs `ghcr.io/google/cadvisor:v0.61.1` and publishes `10.0.0.51:8098`. A direct scrape keeps cAdvisor's metric names, which the public Grafana dashboards query. Option 2 needs no host port, but it puts the collector in the path and its name translation can add suffixes such as `_total`.

The container mounts the host root read-only, as the upstream README does, but it is not privileged. The metric groups enabled here should not need it, and `/dev/kmsg` is passed in for OOM events. `process` metrics do need it: add `privileged: true` and `pid: host`, and remove `process` from `--disable_metrics`. The Docker socket still gives the container root-equivalent access. The UI has no login, so the port is bound to the LAN address and Traefik has no route to it.

`disk` metrics are off because cAdvisor does not report per-container filesystem usage for the `btrfs` driver. Disk I/O is a separate metric group and stays on. `percpu` is off to keep the series count down. The only container label exported is `com.docker.compose.project`, which appears as `container_label_com_docker_compose_project`. Unraid-managed containers do not have it.

## Consequences

Deploy after the push:

```bash
git -C /mnt/cache/compose/homelab pull --ff-only
docker compose -f /mnt/cache/compose/homelab/compose_stacks/cadvisor/docker-compose.yml up -d
```

The scrape job lives in `/mnt/user/appdata/prometheus/etc/prometheus.yml`, which is not in git. Add this under `scrape_configs`:

```yaml
  - job_name: cadvisor
    static_configs:
      - targets: ["10.0.0.51:8098"]
    metric_relabel_configs:
      # One veth per running container, renamed on every recreate.
      - source_labels: [interface]
        regex: veth.*
        action: drop
```

Check the file and reload Prometheus:

```bash
docker exec prometheus promtool check config /etc/prometheus/prometheus.yml
docker kill -s HUP prometheus
```

`up{job="cadvisor"}` should be 1, and `count(container_last_seen{name!=""})` should match the number of running containers.

Running without `privileged` is untested on this host. After the first deploy, `docker logs cadvisor` should not contain `Could not configure a source for OOM detection`, and `container_network_receive_bytes_total{name!=""}` should return data. If either check fails, add `privileged: true`.

Filter on `name!=""` in queries. The series without a name is the host's root cgroup.

Per-container disk usage stays unavailable while Docker uses `btrfs`. The fill level of the whole Docker image is `node_filesystem_avail_bytes{mountpoint="/var/lib/docker"}` from node_exporter.
