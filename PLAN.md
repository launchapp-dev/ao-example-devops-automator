# DevOps Automator — Example Plan

## Overview

Infrastructure audit and automation pipeline that analyzes a project's DevOps setup,
identifies improvements, generates Infrastructure-as-Code, performs security review,
and applies changes — with manual approval gates before any destructive operations.

**Vertical:** Infrastructure / DevOps
**Key AO Features:** Command phases, security review agent, manual approval gates, GitHub MCP, tools allowlist

---

## Agent Roster

| Agent | Model | Role |
|---|---|---|
| **infra-scanner** | claude-haiku-4-5 | Fast scan of project files to catalog current infrastructure setup |
| **improvement-analyst** | claude-sonnet-4-6 | Analyzes gaps, identifies improvements, prioritizes recommendations |
| **iac-generator** | claude-sonnet-4-6 | Generates Terraform/Docker/CI configs from improvement plan |
| **security-reviewer** | claude-opus-4-6 | Deep security audit of proposed IaC changes — the gatekeeper |
| **change-applier** | claude-sonnet-4-6 | Applies approved changes, creates PR via GitHub MCP |
| **reporter** | claude-haiku-4-5 | Generates final audit report and change summary |

### Model Rationale
- **Haiku** for scanner/reporter — fast, cheap, structured extraction tasks
- **Sonnet** for analyst/generator/applier — good balance of reasoning and speed
- **Opus** for security reviewer — highest stakes phase, needs deepest reasoning

---

## Phase Pipeline

### Phase 1: `scan-infrastructure` (command)
- Runs `scripts/scan-infra.sh` — discovers Dockerfiles, Terraform files, CI configs, k8s manifests, Makefiles, docker-compose files, shell scripts
- Outputs `workspace/infra-manifest.json` — catalog of all infrastructure files found with file paths, types, and sizes

### Phase 2: `catalog-setup` (agent: infra-scanner)
- Reads the manifest and each discovered file
- Produces `workspace/infra-catalog.md` — detailed documentation of current infrastructure:
  - What container images are used, what base images
  - What CI/CD is configured (GitHub Actions, etc.)
  - What IaC exists (Terraform state, modules, providers)
  - What deployment targets (k8s, ECS, bare metal, etc.)
  - What monitoring/logging is in place
  - What secrets management approach

### Phase 3: `analyze-improvements` (agent: improvement-analyst)
- Reads `workspace/infra-catalog.md`
- Uses sequential-thinking to systematically assess each area
- Produces `workspace/improvement-plan.json`:
  ```json
  {
    "summary": { "critical": N, "high": N, "medium": N, "low": N },
    "improvements": [
      {
        "id": "IMP-001",
        "area": "containerization|ci_cd|iac|monitoring|security|networking",
        "priority": "critical|high|medium|low",
        "title": "string",
        "current_state": "string",
        "proposed_change": "string",
        "effort": "trivial|small|medium|large",
        "risk": "low|medium|high",
        "files_affected": ["string"]
      }
    ]
  }
  ```

### Phase 4: `generate-iac` (agent: iac-generator)
- Reads improvement plan and current infra catalog
- Generates actual IaC files into `workspace/proposed-changes/`:
  - Terraform configs (`.tf` files)
  - Dockerfiles / docker-compose updates
  - CI/CD workflow files (GitHub Actions YAML)
  - Kubernetes manifests if applicable
  - Shell scripts for operational tasks
- Also produces `workspace/change-manifest.json` listing every file created/modified with a description

### Phase 5: `validate-iac` (command)
- Runs `scripts/validate-iac.sh`:
  - `terraform validate` on any .tf files (if terraform is available)
  - `docker build --check` / Dockerfile linting
  - YAML syntax validation on CI/CD configs
  - Basic shell script linting (shellcheck if available)
- Outputs `workspace/validation-results.json`
- Exit code 0 = pass, non-zero = fail (routes back to generate-iac)

### Phase 6: `security-review` (agent: security-reviewer)
- Reads ALL proposed changes and the improvement plan
- Deep security audit checking for:
  - Hardcoded secrets or credentials
  - Overly permissive IAM policies
  - Containers running as root
  - Missing network policies
  - Unencrypted data at rest/in transit
  - Missing security headers in CI/CD
  - Supply chain risks (untrusted base images, unpinned dependencies)
  - Exposed ports and services
- Produces `workspace/security-report.json`:
  ```json
  {
    "verdict": "approve|rework|reject",
    "risk_level": "low|medium|high|critical",
    "findings": [
      {
        "id": "SEC-001",
        "severity": "critical|high|medium|low|info",
        "category": "secrets|iam|container|network|encryption|supply_chain|ci_cd",
        "file": "string",
        "line": "number or null",
        "finding": "string",
        "recommendation": "string"
      }
    ]
  }
  ```
- **Decision contract:** approve / rework / reject

### Phase 7: `manual-approval` (manual)
- Human reviews:
  - The improvement plan (what changes are proposed)
  - The security report (any findings)
  - The actual generated IaC files
- Options: **apply** (proceed), **rework** (back to generate-iac), **abort** (stop)

### Phase 8: `apply-changes` (agent: change-applier)
- Copies approved files from `workspace/proposed-changes/` to their target locations
- Creates a git branch via GitHub MCP
- Commits changes with descriptive messages
- Opens a pull request with the audit report as PR description
- Produces `workspace/apply-log.json` with PR URL and commit details

### Phase 9: `generate-report` (agent: reporter)
- Reads all workspace artifacts
- Produces `output/audit-report.md`:
  - Infrastructure overview
  - Improvements identified (with priority)
  - Changes applied
  - Security findings and mitigations
  - PR link
  - Recommendations for follow-up

### Phase 10: `finalize` (command)
- Assembles output package into `output/`
- Copies key artifacts for easy access

---

## Workflow Routing

```
scan-infrastructure
  → catalog-setup
    → analyze-improvements
      → generate-iac
        → validate-iac
          ├─ FAIL → generate-iac (max 2 reroutes)
          └─ PASS → security-review
                      ├─ reject → generate-iac (with security feedback, max 2)
                      ├─ rework → generate-iac (with security feedback, max 2)
                      └─ approve → manual-approval
                                    ├─ abort → (stop)
                                    ├─ rework → generate-iac (max 2)
                                    └─ apply → apply-changes
                                                → generate-report
                                                  → finalize
```

---

## Workflows

### `full-audit` (default)
Complete pipeline: scan → analyze → generate → security review → manual approve → apply → report.

### `audit-only`
Scan and analyze only — produces improvement plan without generating or applying changes.
Phases: scan-infrastructure → catalog-setup → analyze-improvements

### `security-check`
Start from existing proposed changes and run security review.
Phases: security-review → generate-report

---

## MCP Servers

| Server | Purpose |
|---|---|
| `filesystem` | Read project files, write workspace artifacts |
| `github` | Create branches, commit changes, open PRs |
| `sequential-thinking` | Structured reasoning for improvement analysis and security review |

---

## Directory Layout

```
devops-automator/
├── .ao/workflows/
│   ├── agents.yaml
│   ├── phases.yaml
│   ├── workflows.yaml
│   └── mcp-servers.yaml
├── CLAUDE.md
├── README.md
├── input/                    # Sample project to audit
│   ├── Dockerfile            # Intentionally imperfect — security issues to find
│   ├── docker-compose.yaml
│   ├── .github/workflows/    # Incomplete CI config
│   │   └── ci.yaml
│   ├── Makefile
│   └── deploy.sh             # Has hardcoded values to flag
├── config/
│   └── audit-rules.yaml      # Security and best-practice rules
├── scripts/
│   ├── scan-infra.sh          # Discovery script for command phase
│   ├── validate-iac.sh        # Validation script for command phase
│   └── finalize.sh            # Output assembly script
├── templates/
│   └── audit-report-template.md
├── workspace/                 # Created at runtime
└── output/                    # Final deliverables
```

---

## Sample Data Design

The `input/` directory contains a deliberately imperfect project setup:

1. **Dockerfile** — runs as root, uses `latest` tag, no multi-stage build, no healthcheck
2. **docker-compose.yaml** — hardcoded ports, no resource limits, no restart policy
3. **ci.yaml** — missing security scanning step, no caching, no artifact upload
4. **deploy.sh** — hardcoded server IPs, no error handling, uses curl without cert verification
5. **Makefile** — basic but missing common targets (lint, test, security-scan)

This gives the pipeline real issues to find, real improvements to suggest, and real IaC to generate.

---

## Key Features Demonstrated

1. **Command phases** — `scan-infra.sh` discovers files, `validate-iac.sh` validates generated code
2. **Security review agent** — Opus-powered deep security audit with structured findings
3. **Manual approval gates** — Human must approve before changes are applied to the codebase
4. **GitHub MCP** — Creates branches and PRs programmatically
5. **Decision contracts** — Security reviewer issues approve/rework/reject verdicts
6. **Multi-model routing** — Haiku for fast scanning, Sonnet for generation, Opus for security
7. **Rework loops** — Failed validation or security review sends back to IaC generation
8. **Tools allowlist** — Agents only get the MCP servers they need (security reviewer doesn't get GitHub access)
