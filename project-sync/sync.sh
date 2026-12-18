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

# Direkt per GraphQL statt `gh project`, das mit manchen Tokens "unknown owner type" meldet.
PROJECT_ID=$(gh api graphql -f owner="$OWNER" -F number="$PROJECT" -f query='
  query($owner: String!, $number: Int!) {
    organization(login: $owner) { projectV2(number: $number) { id } }
  }' --jq '.data.organization.projectV2.id')
if [[ -z "$PROJECT_ID" || "$PROJECT_ID" == null ]]; then
  echo "Project $OWNER/$PROJECT nicht gefunden – fehlt dem Token der Scope 'project' oder 'read:org'?" >&2
  exit 1
fi

gh api graphql --paginate -f id="$PROJECT_ID" -f query='
  query($id: ID!, $endCursor: String) {
    node(id: $id) {
      ... on ProjectV2 {
        items(first: 100, after: $endCursor) {
          nodes { content { ... on Issue { url } ... on PullRequest { url } } }
          pageInfo { hasNextPage endCursor }
        }
      }
    }
  }' --jq '.data.node.items.nodes[].content.url // empty' | sort -u > "$existing"
echo "Project $OWNER/$PROJECT enthält $(wc -l < "$existing") Issues/PRs."

added=0
failed=0
while read -r repo; do
  repo="${repo%%#*}"
  repo="${repo//[[:space:]]/}"
  [[ -z "$repo" ]] && continue

  entries=$( {
    gh issue list -R "$OWNER/$repo" --state open --limit 1000 --json id,url --jq '.[] | "\(.id) \(.url)"'
    gh pr list    -R "$OWNER/$repo" --state open --limit 1000 --json id,url --jq '.[] | "\(.id) \(.url)"'
  } | sort -u)

  while read -r node_id url; do
    [[ -z "$url" ]] && continue
    grep -qxF "$url" "$existing" && continue
    if [[ "$DRY_RUN" == 1 ]]; then
      echo "fehlt: $url"
    elif gh api graphql -f project="$PROJECT_ID" -f content="$node_id" -f query='
        mutation($project: ID!, $content: ID!) {
          addProjectV2ItemById(input: {projectId: $project, contentId: $content}) { item { id } }
        }' > /dev/null; then
      echo "hinzugefügt: $url"
      added=$((added + 1))
    else
      echo "FEHLER: $url" >&2
      failed=$((failed + 1))
    fi
  done <<< "$entries"
done < "$REPO_FILE"

echo "Fertig: $added hinzugefügt, $failed Fehler."
[[ "$failed" -eq 0 ]]
