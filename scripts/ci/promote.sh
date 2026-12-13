#!/usr/bin/env bash
# Writes released image digests into the dev values file and merges the
# change into main through a pull request (main is protected: every change,
# including the pipeline's own, goes through a PR). Argo CD then rolls the
# new images out.
#
#   scripts/ci/promote.sh <dir with one file per service containing its digest>
#
# Needs GH_TOKEN with contents: write and pull-requests: write, and the repo
# setting "Allow GitHub Actions to create and approve pull requests".
set -euo pipefail

digest_dir="${1:?usage: promote.sh <digest dir>}"
values="helm/online-boutique/values-dev.yaml"
branch="release/dev-${GITHUB_RUN_ID:-local}-${GITHUB_RUN_ATTEMPT:-1}"

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

services=$(find "$digest_dir" -type f -printf '%f ' | xargs)

apply_digests() {
  for file in "$digest_dir"/*; do
    scripts/set-image-digest.py "$values" "$(basename "$file")" "$(cat "$file")"
  done
}

git fetch origin main
git checkout -B "$branch" origin/main
apply_digests
if git diff --quiet -- "$values"; then
  echo "Digests unchanged; nothing to release."
  exit 0
fi
git add "$values"
git commit -m "chore(deploy): release ${services} to dev" \
  -m "Images built from ${GITHUB_SHA:-local} were scanned, signed and given an SBOM."
git push --force origin "$branch"

pr_url=$(gh pr create --base main --head "$branch" \
  --title "Release to dev: ${services}" \
  --body "Automated release from run ${GITHUB_SERVER_URL:-}/${GITHUB_REPOSITORY:-}/actions/runs/${GITHUB_RUN_ID:-local}. Every image here was scanned by Trivy, given a CycloneDX SBOM and signed with cosign keyless, and both were verified before this PR was opened.")
echo "Opened $pr_url"

# Another release may merge first: rebase onto it and retry.
for attempt in 1 2 3 4 5; do
  if gh pr merge "$branch" --merge --delete-branch; then
    echo "Released ${services}: $pr_url" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
    exit 0
  fi
  echo "Merge failed (attempt ${attempt}); rebasing on latest main"
  git fetch origin main
  git reset --hard origin/main
  apply_digests
  git add "$values"
  git commit -m "chore(deploy): release ${services} to dev" || { gh pr close "$branch" --delete-branch; exit 0; }
  git push --force origin "$branch"
  sleep $((attempt * 5))
done
echo "Could not merge $pr_url after 5 attempts" >&2
exit 1
