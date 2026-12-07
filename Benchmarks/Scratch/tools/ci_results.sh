#!/bin/sh
# usage: ci_results.sh <run id> <out-dir> : writes ci-<job>.txt for each job of a CI run that ran tests, with the line of
# the unit tests and the lines of the differential suites. Needs gh and a repository in GH_REPO or the current directory.
set -eu
run="$1"; out="$2"
repo="${GH_REPO:-$(gh repo view --json nameWithOwner --jq .nameWithOwner 2>/dev/null || git remote get-url origin | sed -E 's#.*[:/]([^/]+/[^/]+)$#\1#; s#\.git$##')}"
gh api "repos/$repo/actions/runs/$run/jobs?per_page=100" --jq '.jobs[] | "\(.id)\t\(.name)"' | while IFS="$(printf '\t')" read -r id name; do
    slug="$(printf '%s' "$name" | tr 'A-Z' 'a-z' | sed -E 's/[^a-z0-9_]+/-/g; s/^-+|-+$//g')"
    gh api "repos/$repo/actions/jobs/$id/logs" | sed -E 's/\x1b\[[0-9;]*m//g; s/^[0-9T:.-]+Z //; s/\r$//' \
        | grep -E 'Test run with [0-9]+ tests|^== (read|write|mutwrite|numbers|incr|misc|mut|ptr|patch|done)( |$)|^checks: |ERROR: AddressSanitizer' > "$out/ci-$slug.txt.new" || true
    if [ -s "$out/ci-$slug.txt.new" ]; then mv "$out/ci-$slug.txt.new" "$out/ci-$slug.txt"; echo "ci-$slug.txt $(grep -c 'failures: 0' "$out/ci-$slug.txt")"; else rm -f "$out/ci-$slug.txt.new"; fi
done
