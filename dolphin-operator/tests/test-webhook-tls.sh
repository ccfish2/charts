#!/usr/bin/env bash
set -euo pipefail

chart_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
disabled="$(helm template webhook-disabled "$chart_dir" --show-only templates/statefulset.yaml)"
enabled="$(helm template webhook-enabled "$chart_dir" --set webhookTls.enabled=true --show-only templates/statefulset.yaml)"
all_enabled="$(helm template webhook-enabled "$chart_dir" --set webhookTls.enabled=true)"

DISABLED="$disabled" ENABLED="$enabled" ALL_ENABLED="$all_enabled" python3 - <<'PY'
import os

disabled = os.environ["DISABLED"]
enabled = os.environ["ENABLED"]
all_enabled = os.environ["ALL_ENABLED"]

for marker in (
    "webhook-certs",
    "dolphin-webhook-tls",
    "/etc/dolphin/webhook-certs",
    "--webhook-enabled=true",
    "--webhook-port=",
    "--webhook-cert-dir=",
    "containerPort: 9444",
    "hostPort: 9444",
):
    if marker in disabled:
        raise SystemExit(f"disabled chart unexpectedly renders webhook TLS marker: {marker}")

for marker in (
    "- name: webhook-certs",
    'mountPath: "/etc/dolphin/webhook-certs"',
    "readOnly: true",
    'secretName: "dolphin-webhook-tls"',
    '- "--webhook-enabled=true"',
    '- "--webhook-port=9444"',
    '- "--webhook-cert-dir=/etc/dolphin/webhook-certs"',
    "containerPort: 9444",
    "hostPort: 9444",
):
    if marker not in enabled:
        raise SystemExit(f"enabled chart is missing webhook TLS marker: {marker}")

for marker in ("kind: Secret", "kind: ValidatingWebhookConfiguration", "name: dolphin-operator-webhook"):
    if marker in all_enabled:
        raise SystemExit(f"chart unexpectedly renders externally managed webhook resource: {marker}")

print("Optional webhook TLS configuration renders as expected")
PY
