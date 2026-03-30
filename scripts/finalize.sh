#!/usr/bin/env bash
# finalize.sh — Assembles the output package and prints a summary
# Usage: finalize.sh <workspace_dir> <output_dir>
set -euo pipefail

WORKSPACE="${1:-workspace}"
OUTPUT="${2:-output}"

mkdir -p "$OUTPUT"

echo "=== DevOps Automator — Run Summary ==="
echo ""

# Copy key artifacts to output/
artifacts=(
  "infra-catalog.md"
  "improvement-plan.json"
  "security-report.json"
  "change-manifest.json"
  "validation-results.json"
  "apply-log.json"
)

echo "Artifacts collected:"
for artifact in "${artifacts[@]}"; do
  src="$WORKSPACE/$artifact"
  if [ -f "$src" ]; then
    cp "$src" "$OUTPUT/$artifact"
    echo "  ✓ $artifact"
  fi
done

# Print improvement summary if available
if [ -f "$WORKSPACE/improvement-plan.json" ]; then
  echo ""
  echo "Improvements identified:"
  python3 << PYEOF
import json
with open("$WORKSPACE/improvement-plan.json") as f:
    plan = json.load(f)
summary = plan.get("summary", {})
print(f"  Critical: {summary.get('critical', 0)}")
print(f"  High:     {summary.get('high', 0)}")
print(f"  Medium:   {summary.get('medium', 0)}")
print(f"  Low:      {summary.get('low', 0)}")
print(f"  Total:    {summary.get('total', 0)}")
PYEOF
fi

# Print security summary if available
if [ -f "$WORKSPACE/security-report.json" ]; then
  echo ""
  echo "Security review:"
  python3 << PYEOF
import json
with open("$WORKSPACE/security-report.json") as f:
    report = json.load(f)
verdict = report.get("verdict", "unknown")
risk = report.get("risk_level", "unknown")
findings = report.get("findings", [])
print(f"  Verdict:   {verdict}")
print(f"  Risk level: {risk}")
print(f"  Findings:  {len(findings)}")
critical = [f for f in findings if f.get("severity") == "critical"]
high     = [f for f in findings if f.get("severity") == "high"]
if critical:
    print(f"  Critical:  {len(critical)}")
if high:
    print(f"  High:      {len(high)}")
PYEOF
fi

# Print PR link if changes were applied
if [ -f "$WORKSPACE/apply-log.json" ]; then
  echo ""
  echo "Changes applied:"
  python3 << PYEOF
import json
with open("$WORKSPACE/apply-log.json") as f:
    log = json.load(f)
print(f"  PR:     {log.get('pr_url', 'N/A')}")
print(f"  Branch: {log.get('branch', 'N/A')}")
print(f"  Files:  {log.get('files_applied', 0)}")
PYEOF
fi

# Print report location
if [ -f "$OUTPUT/audit-report.md" ]; then
  echo ""
  echo "Full report: $OUTPUT/audit-report.md"
fi

echo ""
echo "Done. Output directory: $OUTPUT/"
