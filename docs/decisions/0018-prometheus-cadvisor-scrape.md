# cAdvisor scrape job in the live Prometheus config

## Context

cAdvisor publishes `10.0.0.51:8098` for Prometheus to scrape ([0017](0017-cadvisor.md)). Prometheus is an Unraid-managed container. Its config is `/mnt/user/appdata/prometheus/etc/prometheus.yml`, which is not in this repo, so a change to it leaves no history here.

## Options

1. Edit the live file in appdata and record the change in this document.
2. Track `prometheus.yml` in this repo and mount it from the NAS checkout. The Unraid template needs a new mount, or Prometheus moves to a Compose stack.

## Choice

Option 1. It adds one job and leaves the Prometheus container as it is. This was added under `scrape_configs` on 2026-12-24:

```yaml
  # Per-container metrics. See docs/decisions/0018-prometheus-cadvisor-scrape.md in the homelab repo.
  - job_name: cadvisor
    static_configs:
      - targets: ["10.0.0.51:8098"]
    metric_relabel_configs:
      # One veth per running container, renamed on every recreate.
      - source_labels: [interface]
        regex: veth.*
        action: drop
```

The job uses the global 15-second scrape interval, which matches cAdvisor's `--housekeeping_interval`. The host's root cgroup reports every host interface, so the relabel rule drops the `veth` ones. Container interfaces such as `eth0` are kept.

## Consequences

The live file is the source of truth and this document is a copy. `git pull` does not change it. Record later scrape changes in `docs/decisions/` too. If they become frequent, option 2 is the next step.

To change the file, edit it on the NAS, then check it and reload:

```bash
docker exec prometheus promtool check config /etc/prometheus/prometheus.yml
docker kill -s HUP prometheus
```

After the first deploy, `up{job="cadvisor"}` was 1, all 22 running containers were reported, and the job added about 2,070 series.

The config from before this change is `prometheus.yml.bak-20261224` in the same directory. To undo the change, remove the job, check, and reload.
