# DevOps Automator — Agent Context

## What This Project Does

This is a DevOps audit and automation pipeline built with AO. It scans a project's
infrastructure setup, identifies improvements, generates IaC fixes, runs security review,
and applies approved changes via GitHub PR — fully automated with a manual approval gate
before anything touches production.

## Directory Layout

```
devops-automator/
├── .ao/workflows/          # AO workflow definitions
│   ├── agents.yaml         # 6 agents: infra-scanner, improvement-analyst, iac-generator,
│   │                       #           security-reviewer, change-applier, reporter
│   ├── phases.yaml         # 10 phases: scan → catalog → analyze → generate → validate
│   │                       #            → security-review → manual-approval → apply → report → finalize
│   ├── workflows.yaml      # 3 workflows: full-audit, audit-only, security-check
│   └── mcp-servers.yaml    # filesystem, github, sequential-thinking, context7
│
├── input/                  # Sample project to audit (deliberately imperfect)
│   ├── Dockerfile          # Single-stage, root user, :latest tag, no healthcheck
│   ├── docker-compose.yaml # Hardcoded credentials, exposed DB ports, no resource limits
│   ├── .github/workflows/ci.yaml  # No security scanning, no caching, direct prod deploy
│   ├── Makefile            # Missing lint/security targets
│   └── deploy.sh           # Hardcoded IPs, no TLS verification, no error handling
│
├── config/
│   └── audit-rules.yaml    # Security and best-practice rules (guides agent reasoning)
│
├── scripts/
│   ├── scan-infra.sh       # Discovery script (runs in command phase)
│   ├── validate-iac.sh     # IaC validation script (runs in command phase)
│   └── finalize.sh         # Output assembly script
│
├── templates/
│   └── audit-report-template.md  # Template for final report
│
├── workspace/              # Created at runtime — all intermediate artifacts
│   ├── infra-manifest.json     # scan output
│   ├── infra-catalog.md        # infra-scanner output
│   ├── improvement-plan.json   # improvement-analyst output
│   ├── proposed-changes/       # iac-generator output (IaC files)
│   ├── change-manifest.json    # iac-generator output (file list)
│   ├── validation-results.json # validate-iac script output
│   ├── security-report.json    # security-reviewer output
│   └── apply-log.json          # change-applier output
│
└── output/                 # Final deliverables
    └── audit-report.md     # reporter output
```

## Workflow Pipelines

### full-audit (default)
Complete pipeline with security review and manual approval gate.
```
scan-infrastructure → catalog-setup → analyze-improvements → generate-iac
→ validate-iac (fail → generate-iac) → security-review (rework/reject → generate-iac)
→ manual-approval → apply-changes → generate-report → finalize
```

### audit-only
Just scan and analyze — no code generation or changes.
```
scan-infrastructure → catalog-setup → analyze-improvements → generate-report → finalize
```

### security-check
Re-run security review on existing workspace/proposed-changes/.
```
security-review → generate-report
```

## Agents

| Agent | Model | MCP Servers | Role |
|---|---|---|---|
| infra-scanner | claude-haiku-4-5 | filesystem, sequential-thinking | Catalogs infrastructure files |
| improvement-analyst | claude-sonnet-4-6 | filesystem, sequential-thinking | Identifies and prioritizes improvements |
| iac-generator | claude-sonnet-4-6 | filesystem, context7 | Generates concrete IaC fixes |
| security-reviewer | claude-opus-4-6 | filesystem, sequential-thinking | Deep security audit (gatekeeper) |
| change-applier | claude-sonnet-4-6 | filesystem, github | Applies changes and creates PR |
| reporter | claude-haiku-4-5 | filesystem | Writes final audit report |

## Key Design Decisions

- **security-reviewer uses Opus** — highest stakes phase; needs strongest reasoning for security
- **security-reviewer has NO GitHub MCP** — intentional isolation; reviewer can't accidentally apply changes
- **Manual approval gate** — human must approve before any changes touch the repo
- **Rework loops** — validation failures and security rework both route back to iac-generator
- **input/ is deliberately flawed** — has real issues to find: hardcoded credentials, root containers,
  exposed DB ports, missing security scanning, no TLS verification
- **config/audit-rules.yaml** — agents are instructed to use this for consistent rule application

## Running Against a Different Project

To audit a different project instead of `input/`, modify the scan command in the phase directive
or pass a different scan directory. The pipeline is designed to work on any directory structure.

## Required Environment Variables

- `GITHUB_TOKEN` — GitHub personal access token (for change-applier to create PRs)
  Scopes needed: `repo`, `workflow`
