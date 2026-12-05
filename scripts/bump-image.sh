#!/usr/bin/env bash
# Set the image tag of one service in one environment, then check it took:
#   scripts/bump-image.sh staging api 1.4.2
# CI runs this after pushing an image; Argo CD deploys the commit.
set -euo pipefail

if [[ $# -ne 3 ]]; then
  echo "usage: $0 <environment> <service> <tag>" >&2
  exit 2
fi
environment=$1 service=$2 tag=$3
root="$(cd "$(dirname "$0")/.." && pwd)"
file="$root/gitops/overlays/$environment/$service/kustomization.yaml"

[[ -f $file ]] || { echo "no overlay at ${file#"$root"/}" >&2; exit 1; }
[[ $tag =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$ ]] || { echo "not a valid image tag: $tag" >&2; exit 1; }

TAG="$tag" yq -i '.images[0].newTag = strenv(TAG)' "$file"

if [[ "$(yq '.images[0].newTag' "$file")" != "$tag" ]]; then
  echo "the tag did not change in ${file#"$root"/}" >&2
  exit 1
fi
echo "${file#"$root"/}: newTag=$tag"
