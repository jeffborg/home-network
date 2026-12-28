#!/usr/bin/env bash
# Fail on a HelmRelease chart Renovate can't see. The regex managers in
# .github/renovate.json5 need a `# renovate:` comment, `chart:` and `version:`
# on consecutive lines; anything else is skipped silently.
set -euo pipefail
cd "$(dirname "$0")/.."

# Hidden from Renovate on purpose.
skip=(
  cluster/core/longhorn-system/helmrelease.yaml  # can't skip minors, see the file
  cluster/apps/cloud9/helmrelease.yaml           # not deployed
  cluster/apps/code-server/helmrelease.yaml      # not deployed
)

mapfile -t files < <(grep -rlE --include='*.yaml' '^kind: HelmRelease' cluster \
  | grep -vxFf <(printf '%s\n' "${skip[@]}") | sort)
[ "${#files[@]}" -gt 0 ] || { echo "no HelmReleases found" >&2; exit 1; }

awk '
  function done() {
    if (chart != "") {
      total++
      if (!(annotated && $0 ~ /^ *version: [^ ]+$/ && FNR == at + 1)) {
        printf "%s:%d: chart %s is invisible to Renovate\n", file, at, chart
        bad++
      }
    }
    chart = ""
  }
  { done() }
  FNR == 1 { prev = "" }
  # A local path (./charts/x) comes from Git and has no version to update.
  /^ *chart: [^ ]+$/ && $2 !~ /^\.?\// {
    chart = $2; at = FNR; file = FILENAME
    annotated = prev ~ /# renovate: (registryUrl=[^ ]+|datasource=[^ ]+ depName=[^ ]+)$/
  }
  { prev = $0 }
  END {
    if (chart != "") { $0 = ""; done() }
    if (bad) {
      print "\nPut one of these directly above `chart:`, with `version:` directly below it:"
      print "  # renovate: registryUrl=https://<helm repo>"
      print "  # renovate: datasource=docker depName=<registry>/<path>/<chart>   (OCI repo)"
      exit 1
    }
    printf "%d charts, all visible to Renovate\n", total
  }
' "${files[@]}"
