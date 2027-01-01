# worker-runner

Runs Claude Opus 5.6 for [worker](https://github.com/agentic-gardening/worker), on Vertex AI, in an OpenShell sandbox.

`run.yml` is dispatched by the worker for one of three jobs: `plan`, `implement` or `revise`. Its result is an artifact
with `result.json` and, when files changed, `change.patch`. It never pushes or comments, and no GitHub write token
exists in this repository.

- The sandbox only holds placeholders for its credentials. OpenShell adds the real ones on the way out, to Vertex AI
  for `claude`, and to GitHub, read-only, for `gh` and `git` in `plan` runs.
- The network is limited to those, the npm registry and GitHub archives: see `openshell/policy.yaml`.
- The image has Node.js, npm, pnpm, git and gh, so only Node.js repositories are supported.
- Limits for one run are at the top of `run.yml`: 150 turns, $20, 75 minutes.

Logs and results are public.

## Set up

| Name | Kind | Value |
|---|---|---|
| `AGENTIC_GCP_WIF_PROVIDER` | secret | Workload Identity provider, full name |
| `AGENTIC_GCP_PROJECT_ID` | secret | GCP project with Claude Opus 5.6 enabled |
| `AGENTIC_GCP_REGION` | variable | Vertex AI region |

The principal only needs `roles/aiplatform.user`. The provider's condition is in the header of `run.yml`.

## Try a run

```sh
gh workflow run run.yml -f name=test-1 -f kind=implement \
  -f source=agentic-gardening/demo-repository -f ref=main \
  -f context='{"issue":{"title":"Add a CONTRIBUTING.md","body":"Short, with the check commands"},"plan":{"touchesWorkflows":false}}'
```
