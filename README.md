# Dolphin Helm charts

This repository contains independently deployable Helm charts:

- `dolphin-operator`: centralized Dolphin operator and NetworkPolicy controller.
- `dolphin-node-agent`: node-local NetworkPolicy enforcement DaemonSet. Each Pod has a Node Agent container and an Envoy sidecar container.

## Install the operator

```bash
helm upgrade --install dolphin-operator ./dolphin-operator \
  --namespace dolphin --create-namespace
```

The operator chart exposes its NetworkPolicy controller gRPC endpoint through a ClusterIP Service on port `50051` by default. Configure `networkPolicyController.enabled=false` to disable it. The current controller gRPC server is leader-scoped and the Service is not leader-aware, so keep `replicaCount: 1` while using the Node Agent.

## Install the Node Agent

Build and publish a multi-architecture Node Agent image first, then install the independent chart:

```bash
helm upgrade --install dolphin-node-agent ./dolphin-node-agent \
  --namespace dolphin \
  --set image.tag=<node-agent-image-tag>
```

By default, the Node Agent connects to `dolphin-operator.dolphin.svc.cluster.local:50051`. If the operator uses a different Helm release name or namespace, override `controller.serviceName` and `controller.namespace`, or set `controller.address` directly.

See each chart's README and values file for configuration and operational limitations.

## Package and publish

```bash
helm package dolphin-operator --destination docs/dolphin-operator
helm repo index docs/dolphin-operator \
  --url https://ccfish2.github.io/charts/dolphin-operator

helm package dolphin-node-agent --destination docs/dolphin-node-agent
helm repo index docs/dolphin-node-agent \
  --url https://ccfish2.github.io/charts/dolphin-node-agent
```
## NetworkPolicy components

The NetworkPolicy deployment uses two independent Helm releases:

1. `dolphin-operator` runs the centralized policy controller and exposes the
   Node Agent gRPC service (default port 50051).
2. `dolphin-node-agent` runs one Node Agent Pod per Linux node, with the
   selected `ebpf` or `nftables` enforcement backend and an Envoy sidecar.

Install the operator first, then the node-agent chart. The node-agent chart
defaults to `enforcement.backend=ebpf`; the current eBPF manager is a fail-closed
scaffold and is not ready for live enforcement yet. Use
`--set enforcement.backend=nftables` for the currently implemented backend.
