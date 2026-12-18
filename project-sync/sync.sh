#!/usr/bin/env bash
# Fügt alle offenen Issues und PRs der Repos aus repos.txt zum GitHub Project hinzu,
# sofern sie dort noch fehlen. Idempotent; braucht `gh` mit project- und repo-Scope.
#
# Aufruf: ./sync.sh [repos.txt]      DRY_RUN=1 ./sync.sh  zeigt nur an, was fehlt.
set -euo pipefail

OWNER="${OWNER:-metricq}"
PROJECT="${PROJECT:-20}"
REPO_FILE="${1:-$(dirname "$0")/repos.txt}"
DRY_RUN="${DRY_RUN:-0}"

existing=$(mktemp)
trap 'rm -f "$existing"' EXIT

gh project item-list "$PROJECT" --owner "$OWNER" --limit 10000 --format json \
  --jq '.items[].content.url // empty' | sort -u > "$existing"
echo "Project $OWNER/$PROJECT enthält $(wc -l < "$existing") Issues/PRs."

added=0
failed=0
while read -r repo; do
  repo="${repo%%#*}"
  repo="${repo//[[:space:]]/}"
  [[ -z "$repo" ]] && continue

  urls=$( {
    gh issue list -R "$OWNER/$repo" --state open --limit 1000 --json url --jq '.[].url'
    gh pr list    -R "$OWNER/$repo" --state open --limit 1000 --json url --jq '.[].url'
  } | sort -u)

  while read -r url; do
    [[ -z "$url" ]] && continue
    grep -qxF "$url" "$existing" && continue
    if [[ "$DRY_RUN" == 1 ]]; then
      echo "fehlt: $url"
    elif gh project item-add "$PROJECT" --owner "$OWNER" --url "$url" > /dev/null; then
      echo "hinzugefügt: $url"
      added=$((added + 1))
    else
      echo "FEHLER: $url" >&2
      failed=$((failed + 1))
    fi
  done <<< "$urls"
done < "$REPO_FILE"

echo "Fertig: $added hinzugefügt, $failed Fehler."
[[ "$failed" -eq 0 ]]
