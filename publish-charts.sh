#!/usr/bin/env bash
# Package every chart in this repo and rebuild ONE Helm repo index in docs/.
#
# Layout (repo root = the GitHub "charts" repo, Pages served from /docs):
#   operator/Chart.yaml  operator/values.yaml  ...   <- chart sources
#   agent/Chart.yaml     agent/values.yaml     ...
#   <third-component>/Chart.yaml ...
#   docs/index.yaml                                  <- single index, ALL charts
#   docs/*.tgz                                       <- every packaged version (flat)
#
# Usage:
#   ./publish-charts.sh                 # auto-detect all chart dirs, package, re-index
#   ./publish-charts.sh operator agent  # only package these dirs (index still covers all tgz)
#   ./publish-charts.sh --migrate       # first: flatten old docs/<name>/*.tgz into docs/
#
# Env: REPO_URL (default https://ccfish2.github.io/charts)
set -euo pipefail

REPO_URL="${REPO_URL:-https://ccfish2.github.io/charts}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOCS="$ROOT/docs"
MIGRATE=0
DIRS=()

for a in "$@"; do
  case "$a" in
    --migrate) MIGRATE=1 ;;
    *) DIRS+=("$a") ;;
  esac
done

command -v helm >/dev/null || { echo "helm not found"; exit 1; }
mkdir -p "$DOCS"
touch "$DOCS/.nojekyll"

# 1. Flatten legacy per-component folders (docs/dolphin-operator/*.tgz -> docs/*.tgz).
#    Needed because `helm repo index` also globs docs/*/*.tgz and prefixes the
#    sub-folder into the URL, which produces doubled paths like
#    .../dolphin-operator/dolphin-operator/x.tgz.
if [[ $MIGRATE -eq 1 ]]; then
  shopt -s nullglob
  for sub in "$DOCS"/*/; do
    for f in "$sub"*.tgz; do
      echo "migrate: $f -> $DOCS/"
      mv -n "$f" "$DOCS/"
    done
    rm -f "$sub/index.yaml"
    rmdir "$sub" 2>/dev/null || echo "note: $sub not empty, left in place (remove it manually)"
  done
  rm -f "$DOCS/index.yaml"
  shopt -u nullglob
fi

# 2. Detect chart dirs.
if [[ ${#DIRS[@]} -eq 0 ]]; then
  for d in "$ROOT"/*/; do
    d="${d%/}"; n="$(basename "$d")"
    [[ "$n" == "docs" || "$n" == .* ]] && continue
    if [[ -f "$d/Chart.yaml" ]]; then
      DIRS+=("$n")
    elif ls "$d" 2>/dev/null | grep -qix 'chart.yaml'; then
      echo "ERROR: $n has a Chart.yaml with wrong case/name. Helm requires exactly 'Chart.yaml' (and 'values.yaml')." >&2
      exit 1
    fi
  done
fi
[[ ${#DIRS[@]} -gt 0 ]] || { echo "No chart directories found."; exit 1; }

# 3. Package each chart into docs/ (flat). Existing older .tgz files are kept.
for n in "${DIRS[@]}"; do
  d="$ROOT/$n"
  [[ -f "$d/Chart.yaml" ]] || { echo "skip $n (no Chart.yaml)"; continue; }
  [[ -f "$d/values.yaml" ]] || echo "WARN: $n/values.yaml missing (file must be named values.yaml)"
  echo "==> packaging $n"
  helm dependency update "$d" >/dev/null 2>&1 || true
  helm package "$d" --destination "$DOCS"
done

# 4. Rebuild the single index from scratch from every .tgz (no --merge, so stale
#    or broken URLs from old indexes can never survive).
helm repo index "$DOCS" --url "$REPO_URL"

# 5. Verify every URL in the index points at a file that exists.
fail=0
while read -r url; do
  f="$DOCS/${url#"$REPO_URL"/}"
  if [[ ! -f "$f" ]]; then echo "MISSING: $url -> $f"; fail=1; fi
done < <(grep -E '^\s+- https?://' "$DOCS/index.yaml" | sed -E 's/^\s+- //')
[[ $fail -eq 0 ]] || { echo "Index references missing files; not safe to push."; exit 1; }

echo
echo "OK. Charts in index:"
grep -E '^  [a-z0-9-]+:$' "$DOCS/index.yaml" | tr -d ' :' | sed 's/^/  - /'
echo
echo "Next: git add docs && git commit -m 'publish charts' && git push"
echo "Then: helm repo add dolphin $REPO_URL && helm repo update"