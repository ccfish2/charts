# dolphin-node-agent Helm chart

Deploys the node-local NetworkPolicy enforcement components as one DaemonSet Pod per Linux node.

Each Pod contains two containers:

- `node-agent`: one Go process containing the controller gRPC client, policy reconciler, nftables Manager, and Proxy Manager. It requires host networking and `NET_ADMIN`.
- `envoy`: the official upstream Envoy image, deployed as a sidecar. The Admin interface is bound to loopback.

The chart is independent of `dolphin-operator`. Install the operator first so its gRPC Service exists. By default, the Node Agent expects an operator Service named `dolphin-operator` in the same namespace, listening on port `50051`. Override `controller.serviceName`, `controller.namespace`, or `controller.address` for other release names or namespaces.

## Install

```bash
helm upgrade --install dolphin-node-agent ./dolphin-node-agent \
  --namespace dolphin \
  --create-namespace \
  --set image.tag=<node-agent-image-tag>
```

## Important limitations

- The initial nftables implementation supports only the currently implemented ingress-isolation subset. Validate against the cluster CNI and existing host firewall rules before enabling enforcement.
- The gRPC transport is currently plaintext and the agent identity is not cryptographically authenticated. Do not expose the endpoint outside the trusted cluster network; add mTLS and node authentication before production.
- Envoy is currently an extension point for future L7/xDS policy. Standard Kubernetes NetworkPolicy enforcement remains in nftables; Envoy is not required for that L3/L4 path.
- Publish the Node Agent image for both `linux/amd64` and `linux/arm64` if the cluster has mixed-architecture nodes.
