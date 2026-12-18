# Project sync

Hält das Org-Project [metricq/20](https://github.com/orgs/metricq/projects/20) mit den
offenen Issues und Pull Requests der Repos aus [`repos.txt`](repos.txt) aktuell.

- Der Workflow [`project-sync.yml`](../.github/workflows/project-sync.yml) läuft stündlich,
  manuell (*Run workflow*) und bei Änderungen an diesem Ordner.
- Er nutzt das Secret `PROJECT_SYNC_TOKEN`: ein PAT mit den Scopes `project` und `repo`.
- Ein Repo aufnehmen oder entfernen: `repos.txt` bearbeiten. Schon vorhandene Einträge im
  Project werden nicht entfernt.

Lokal ausführen (braucht `gh auth refresh -s project`):

```bash
DRY_RUN=1 ./project-sync/sync.sh   # nur anzeigen, was fehlt
./project-sync/sync.sh
```
