# Dolphin Operator chart

## Optional webhook TLS

Set `webhookTls.enabled=true` to enable the webhook server and mount its existing Kubernetes TLS Secret read-only into the operator container. By default, the webhook remains disabled. When enabled, the chart uses Secret `dolphin-webhook-tls`, mounts it at `/etc/dolphin/webhook-certs`, and configures port `9444`; override these with `webhookTls.secretName`, `webhookTls.mountPath`, and `webhookTls.port`.

The Secret must already exist in the release namespace and contain the standard `tls.crt` and `tls.key` keys. The chart does not create or modify the Secret, Service, or ValidatingWebhookConfiguration; manage those separately as needed. If you override `webhookTls.port`, update the external webhook Service's `targetPort` to match.

## NetworkPolicy deployment

The operator chart deploys the centralized NetworkPolicy controller and its
gRPC Service (default port 50051). The node-local enforcement agent is packaged
as a separate `dolphin-node-agent` chart and must be installed separately after
the operator. This keeps controller and DaemonSet lifecycle/image upgrades
independent. See the charts repository README for the two-release install
sequence and backend selection.
