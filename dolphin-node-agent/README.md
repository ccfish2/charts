# dolphin-node-agent Helm chart

Deploys one Node Agent DaemonSet Pod per Linux node. The chart is independent
of `dolphin-operator`; install the operator first so its gRPC Service exists.

Each Pod contains:

- `node-agent`: one Go process containing the gRPC client, desired-state
  reconciler, exactly one selected L3/L4 backend, and the Proxy Manager.
- `envoy`: the upstream Envoy sidecar used for L7/DNS-aware enforcement.

## Enforcement backend

Select exactly one backend for the Node Agent process:

```yaml
enforcement:
  backend: ebpf       # default; target backend
  # backend: nftables # compatibility backend
```

The eBPF chart configuration mounts host bpffs and kernel BTF, sets
`EBPF_PIN_PATH` (default `/sys/fs/bpf/dolphin`) for agent-owned pinned objects,
and grants the configured Linux capabilities (`BPF`, `PERFMON`, `NET_ADMIN`, `SYS_RESOURCE` by
default). The DaemonSet uses host networking. The host must already have bpffs
mounted at `enforcement.ebpf.bpffsPath` and expose kernel BTF at
`enforcement.ebpf.kernelBTFPath`. Review these privileges against your kernel
and cluster security requirements before deployment.

**Implementation status:** the eBPF manager is currently a fail-closed
scaffold. It does not yet load programs, attach hooks, or populate maps. It
returns an explicit not-implemented error when a policy snapshot is applied;
it never falls back to nftables. Therefore, keep `backend: nftables` for live
policy enforcement until the eBPF implementation and parity tests are complete.

## Install

```bash
helm upgrade --install dolphin-operator ./dolphin-operator \
  --namespace dolphin --create-namespace

helm upgrade --install dolphin-node-agent ./dolphin-node-agent \
  --namespace dolphin \
  --set image.tag=<node-agent-image-tag>
```

The default controller address targets `dolphin-operator.dolphin.svc.cluster.local:50051`.
Override `controller.serviceName`, `controller.namespace`, or `controller.address`
when using different release names or namespaces.

## Build images

Build and publish a multi-architecture image for amd64 and arm64:

```bash
make docker-node-agent-image-multiarch \
  NODE_AGENT_IMAGE_TAG=<tag> PLATFORMS=linux/amd64,linux/arm64
```

Envoy Admin is configured on loopback and should not be exposed as a Service.
The controller-agent gRPC transport is currently plaintext; restrict it to a
trusted cluster network until authenticated transport is implemented.

## Chart verification

Run `tests/test-backend-rendering.sh` with Helm and PyYAML installed. It
checks that the default render selects eBPF with the expected BPF capabilities
and host mounts, while an explicit nftables render selects only NET_ADMIN and
removes the eBPF mounts.


### eBPF backend status

The Node Agent image compiles and ships a CO-RE TC object for the selected
architecture. The current loader attaches pass-through ingress/egress programs
to host-side workload veth interfaces. Non-empty policy snapshots are
rejected until the L3/L4 policy compiler is implemented; this backend is not
yet a functional NetworkPolicy enforcement replacement for nftables.

For Linux 5.4 kernels, the default capability list uses `SYS_ADMIN` because
`CAP_BPF` and `CAP_PERFMON` are not available there. Newer kernels can override
`enforcement.ebpf.capabilities` with the narrower capabilities they support.
