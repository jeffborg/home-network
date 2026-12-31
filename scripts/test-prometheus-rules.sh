#!/usr/bin/env bash
# Runs the promtool unit tests in tests/prometheus against the PrometheusRules
# they cover. Keep PROMETHEUS_VERSION at the cluster's (kube-prometheus-stack's default).
set -euo pipefail
cd "$(dirname "$0")/.."
image=quay.io/prometheus/prometheus:${PROMETHEUS_VERSION:-v3.16.0}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
yq '.spec' cluster/core/monitoring-system/snmp-prometheusrule.yaml > "$work/snmp-rules.yaml"
yq '.spec' cluster/core/monitoring-system/unifi-prometheusrule.yaml > "$work/unifi-rules.yaml"
yq '.spec' cluster/core/monitoring-system/piraeus-prometheusrule.yaml > "$work/piraeus-rules.yaml"
yq '.spec' cluster/core/monitoring-system/mariadb-prometheusrule.yaml > "$work/mariadb-rules.yaml"
yq '.spec' cluster/core/monitoring-system/wdmycloud-prometheusrule.yaml > "$work/wdmycloud-rules.yaml"
yq '.spec' cluster/core/monitoring-system/unattended-upgrades-prometheusrule.yaml > "$work/unattended-upgrades-rules.yaml"
cp tests/prometheus/*.test.yaml "$work/"
chmod -R a+rX "$work"  # promtool runs as nobody
cd "$work"
docker run --rm -v "$work:/w" -w /w --entrypoint promtool "$image" test rules ./*.test.yaml
