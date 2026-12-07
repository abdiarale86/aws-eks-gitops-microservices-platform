#!/usr/bin/env bash
# Installs a pinned CLI release into ~/.local/bin after verifying its SHA-256
# against the checksum file published with the same release.
#
#   scripts/ci/install-tool.sh kubeconform|kyverno|actionlint|trivy
set -euo pipefail

KUBECONFORM_VERSION="v0.7.0"
KYVERNO_VERSION="v1.20.0"
ACTIONLINT_VERSION="1.7.11"
TRIVY_VERSION="0.76.2"

tool="${1:?usage: install-tool.sh <tool>}"
bin_dir="${HOME}/.local/bin"
mkdir -p "$bin_dir"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"

case "$tool" in
  kubeconform)
    base="https://github.com/yannh/kubeconform/releases/download/${KUBECONFORM_VERSION}"
    asset="kubeconform-linux-amd64.tar.gz"; sums="CHECKSUMS" ;;
  kyverno)
    base="https://github.com/kyverno/kyverno/releases/download/${KYVERNO_VERSION}"
    asset="kyverno-cli_${KYVERNO_VERSION}_linux_x86_64.tar.gz"; sums="checksums.txt" ;;
  actionlint)
    base="https://github.com/rhysd/actionlint/releases/download/v${ACTIONLINT_VERSION}"
    asset="actionlint_${ACTIONLINT_VERSION}_linux_amd64.tar.gz"; sums="actionlint_${ACTIONLINT_VERSION}_checksums.txt" ;;
  trivy)
    base="https://github.com/aquasecurity/trivy/releases/download/v${TRIVY_VERSION}"
    asset="trivy_${TRIVY_VERSION}_Linux-64bit.tar.gz"; sums="trivy_${TRIVY_VERSION}_checksums.txt" ;;
  *) echo "unknown tool: $tool" >&2; exit 1 ;;
esac

curl -fsSLO "${base}/${asset}"
curl -fsSLO "${base}/${sums}"
grep " ${asset}\$" "$sums" | sha256sum -c -
tar -xzf "$asset" "$tool"
install -m 0755 "$tool" "$bin_dir/$tool"
echo "${bin_dir}" >> "${GITHUB_PATH:-/dev/null}"
case "$tool" in
  kubeconform) "$bin_dir/$tool" -v ;;
  actionlint)  "$bin_dir/$tool" -version | head -1 ;;
  *)           "$bin_dir/$tool" version | head -1 ;;
esac || true
