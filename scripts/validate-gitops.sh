#!/usr/bin/env bash
# Build every kustomization under gitops/ and validate the result against the Kubernetes
# schemas plus the CRDs in use (Argo CD, Istio, External Secrets, Prometheus Operator,
# cert-manager, VPA). Needs kustomize and kubeconform on PATH.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
kubernetes_version="${KUBERNETES_VERSION:-1.34.0}"
schemas=(
  -strict
  -summary
  -kubernetes-version "$kubernetes_version"
  -schema-location default
  -schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'
)

status=0
while IFS= read -r dir; do
  echo "== ${dir#"$root"/}"
  if ! kustomize build "$dir" </dev/null | kubeconform "${schemas[@]}" -; then
    status=1
  fi
done < <(find "$root/gitops" -name kustomization.yaml -not -path '*/base/*' -exec dirname {} \; | sort)

echo "== gitops/apps"
kubeconform "${schemas[@]}" "$root"/gitops/apps/*/*.yaml || status=1

exit "$status"
