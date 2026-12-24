#!/usr/bin/env bash
set -euo pipefail

chart_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
rendered_default="$(helm template backend-default "$chart_dir")"
rendered_nft="$(helm template backend-nft "$chart_dir" --set enforcement.backend=nftables)"

RENDERED_DEFAULT="$rendered_default" RENDERED_NFT="$rendered_nft" python3 - <<'PY'
import os
import yaml


def daemonset(raw):
    docs = [doc for doc in yaml.safe_load_all(raw) if isinstance(doc, dict)]
    return next(doc for doc in docs if doc.get("kind") == "DaemonSet")


def container(ds):
    return next(c for c in ds["spec"]["template"]["spec"]["containers"] if c["name"] == "node-agent")


def check(raw, backend):
    ds = daemonset(raw)
    c = container(ds)
    env = {item["name"]: item.get("value") for item in c.get("env", [])}
    assert env.get("NODE_AGENT_BACKEND") == backend, env
    spec = ds["spec"]["template"]["spec"]
    caps = set(c.get("securityContext", {}).get("capabilities", {}).get("add", []))
    if backend == "ebpf":
        assert {"BPF", "PERFMON", "NET_ADMIN", "SYS_RESOURCE"}.issubset(caps), caps
        assert any(v["name"] == "bpffs" for v in spec.get("volumes", []))
        assert any(v["name"] == "kernel-btf" for v in spec.get("volumes", []))
    else:
        assert caps == {"NET_ADMIN"}, caps
        assert not any(v["name"] in {"bpffs", "kernel-btf"} for v in spec.get("volumes", []))

check(os.environ["RENDERED_DEFAULT"], "ebpf")
check(os.environ["RENDERED_NFT"], "nftables")
print("Node Agent backend rendering checks passed")
PY
