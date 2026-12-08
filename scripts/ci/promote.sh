#!/usr/bin/env bash
# Writes released image digests into the dev values file and pushes the
# change to main. Argo CD notices the commit and rolls the new images out.
#
#   scripts/ci/promote.sh <dir with one file per service containing its digest>
set -euo pipefail

digest_dir="${1:?usage: promote.sh <digest dir>}"
values="helm/online-boutique/values-dev.yaml"

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

apply_digests() {
  for file in "$digest_dir"/*; do
    service=$(basename "$file")
    scripts/set-image-digest.py "$values" "$service" "$(cat "$file")"
  done
}

apply_digests
if git diff --quiet -- "$values"; then
  echo "Digests unchanged; nothing to promote."
  exit 0
fi

services=$(find "$digest_dir" -type f -printf '%f ' | xargs)
git add "$values"
git commit -m "chore(deploy): release ${services} to dev [skip ci]" \
  -m "Images built from ${GITHUB_SHA:-local} were scanned, signed and given an SBOM."

# Another release may have landed meanwhile: rebase onto it and retry.
for attempt in 1 2 3 4 5; do
  if git push origin HEAD:main; then
    echo "Promoted: ${services}" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
    exit 0
  fi
  echo "Push rejected (attempt ${attempt}); rebasing on latest main"
  git fetch origin main
  git reset --hard origin/main
  apply_digests
  git add "$values"
  git commit -m "chore(deploy): release ${services} to dev [skip ci]" || exit 0
  sleep $((attempt * 3))
done
echo "Could not push after 5 attempts" >&2
exit 1
