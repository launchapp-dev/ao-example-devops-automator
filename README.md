# DevOps Automator

Audit your infrastructure, generate IaC improvements, and ship a PR — with a security review
and manual approval gate before anything touches production.

---

## Workflow Diagram

```
┌─────────────────────────────────────────────────────────────────────┐
│                         full-audit workflow                          │
└─────────────────────────────────────────────────────────────────────┘

  [command] scan-infrastructure
       │  scripts/scan-infra.sh → workspace/infra-manifest.json
       ▼
  [agent: infra-scanner / haiku] catalog-setup
       │  reads manifest + all files → workspace/infra-catalog.md
       ▼
  [agent: improvement-analyst / sonnet] analyze-improvements
       │  sequential reasoning → workspace/improvement-plan.json
       ▼
  [agent: iac-generator / sonnet] generate-iac  ◄──────────────────┐
       │  generates IaC files → workspace/proposed-changes/         │
       │  writes workspace/change-manifest.json                     │
       ▼                                                             │
  [command] validate-iac                                             │
       │  YAML/JSON/Dockerfile/Terraform validation                 │
       ├─ FAIL ──────────────────────────────────────────────────────┘ (max 2)
       ▼                                                             │
  [agent: security-reviewer / OPUS] security-review  ◄─────────────┤
       │  deep security audit → workspace/security-report.json      │
       ├─ rework / reject ───────────────────────────────────────────┘ (max 2)
       ▼
  [manual] manual-approval
       │  human reviews improvement plan, security report, IaC files
       ├─ rework → generate-iac (max 2)
       ├─ abort → finalize (stop)
       ▼
  [agent: change-applier / sonnet] apply-changes
       │  copies files, creates branch, opens GitHub PR
       ▼
  [agent: reporter / haiku] generate-report
       │  assembles → output/audit-report.md
       ▼
  [command] finalize
       └── prints summary, copies artifacts to output/
```

---

## Quick Start

```bash
cd examples/devops-automator

# Set required environment variable
export GITHUB_TOKEN=your_token_here

# Start the daemon and run the full audit on the sample input/
ao daemon start
ao queue enqueue --title "audit-run-1" --description "Audit the sample input project" --workflow-ref full-audit

# Watch progress
ao daemon stream --pretty

# View the final report
cat output/audit-report.md
```

### Audit a different project

```bash
# Edit the scan command in .ao/workflows/phases.yaml to point at your project directory
# Then run:
ao queue enqueue --title "my-project-audit" --description "Audit my project" --workflow-ref full-audit
```

### Audit only (no changes)

```bash
ao queue enqueue --title "audit-only-run" --description "Audit without applying changes" --workflow-ref audit-only
```

---

## Agents

| Agent | Model | Role |
|---|---|---|
| **infra-scanner** | claude-haiku-4-5 | Reads all infrastructure files and catalogs the current setup |
| **improvement-analyst** | claude-sonnet-4-6 | Systematically identifies and prioritizes infrastructure improvements |
| **iac-generator** | claude-sonnet-4-6 | Generates concrete Terraform, Dockerfile, and CI/CD fixes |
| **security-reviewer** | claude-opus-4-6 | Deep security audit — checks for secrets, IAM, container, network issues |
| **change-applier** | claude-sonnet-4-6 | Copies approved files and opens a GitHub PR |
| **reporter** | claude-haiku-4-5 | Writes the final audit report for engineers and managers |

---

## AO Features Demonstrated

| Feature | Where |
|---|---|
| **Command phases** | `scan-infrastructure` (discovery), `validate-iac` (syntax checks), `finalize` |
| **Multi-model routing** | Haiku for fast tasks, Sonnet for generation, Opus for security gating |
| **Decision contracts** | `security-review` emits approve/rework/reject verdict |
| **Manual approval gate** | `manual-approval` pauses pipeline for human review |
| **Rework loops** | Validation failure → back to `generate-iac`; security rework → back to `generate-iac` |
| **GitHub MCP** | `change-applier` creates branch, commits, opens PR |
| **Tools isolation** | `security-reviewer` has NO GitHub access — intentional separation of concerns |
| **Multiple workflows** | `full-audit`, `audit-only`, `security-check` for different use cases |

---

## What Gets Audited

The `input/` directory contains a sample Node.js project with deliberate infrastructure issues:

| File | Issues |
|---|---|
| `input/Dockerfile` | Runs as root, `:latest` tag, no multi-stage, no HEALTHCHECK |
| `input/docker-compose.yaml` | Hardcoded credentials, database port exposed publicly, no resource limits |
| `input/.github/workflows/ci.yaml` | No security scanning, no caching, deploys directly to production |
| `input/deploy.sh` | Hardcoded server IPs, `curl -k` (no TLS verification), no error handling |
| `input/Makefile` | Missing `lint`, `security-scan`, `test-coverage` targets |

---

## Requirements

| Requirement | Notes |
|---|---|
| `GITHUB_TOKEN` | GitHub PAT with `repo` + `workflow` scopes (for change-applier) |
| Python 3 | Used in command phase scripts |
| Node.js + npx | For MCP servers |
| `terraform` | Optional — for Terraform validation in `validate-iac` |
| `shellcheck` | Optional — for shell script linting in `validate-iac` |

---

## Workspace Artifacts

All intermediate artifacts are written to `workspace/` during the run:

| File | Produced By |
|---|---|
| `workspace/infra-manifest.json` | `scan-infrastructure` command |
| `workspace/infra-catalog.md` | `catalog-setup` agent |
| `workspace/improvement-plan.json` | `analyze-improvements` agent |
| `workspace/proposed-changes/` | `generate-iac` agent |
| `workspace/change-manifest.json` | `generate-iac` agent |
| `workspace/validation-results.json` | `validate-iac` command |
| `workspace/security-report.json` | `security-review` agent |
| `workspace/apply-log.json` | `apply-changes` agent |
| `output/audit-report.md` | `generate-report` agent |
