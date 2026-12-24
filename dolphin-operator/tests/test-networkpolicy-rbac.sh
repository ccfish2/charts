#!/usr/bin/env bash
set -euo pipefail

chart_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
rendered="$(helm template networkpolicy-rbac-test "$chart_dir" --set rbac.create=true --show-only templates/clusterrole.yaml)"

RENDERED="$rendered" python3 - <<'PY'
import os
import re

manifest = os.environ["RENDERED"]
rule = re.search(
    r'(?m)^- apiGroups: \["networking\.k8s\.io"\]\n[ \t]+resources: \["networkpolicies"\]\n[ \t]+verbs: \[([^\]]+)\]',
    manifest,
)
if rule is None:
    raise SystemExit("rendered ClusterRole is missing networking.k8s.io/networkpolicies RBAC")

verbs = set(re.findall(r'"([^"]+)"', rule.group(1)))
missing = {"get", "list", "watch"} - verbs
if missing:
    raise SystemExit(f"NetworkPolicy RBAC is missing verbs: {sorted(missing)}")

for resource in ("ciliumnetworkpolicies", "ciliumclusterwidenetworkpolicies"):
    cilium_rule = re.search(
        rf'(?m)^- apiGroups: \["cilium\.io"\]\n[ \t]+resources:\n(?:[ \t]+- [^\n]+\n)+[ \t]+verbs: \[([^\]]+)\]',
        manifest,
    )
    if cilium_rule is None or resource not in cilium_rule.group(0):
        raise SystemExit(f"rendered ClusterRole is missing cilium.io/{resource} RBAC")
    cilium_verbs = set(re.findall(r'"([^"]+)"', cilium_rule.group(1)))
    missing = {"get", "list", "watch"} - cilium_verbs
    if missing:
        raise SystemExit(f"Cilium RBAC for {resource} is missing verbs: {sorted(missing)}")

print("NetworkPolicy and Cilium NetworkPolicy cache RBAC is present")
PY
