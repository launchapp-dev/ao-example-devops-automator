#!/usr/bin/env bash
# validate-iac.sh — Validates generated IaC files for syntax correctness
# Usage: validate-iac.sh <proposed_changes_dir> <output_json>
set -uo pipefail

CHANGES_DIR="${1:-workspace/proposed-changes}"
OUTPUT_FILE="${2:-workspace/validation-results.json}"

if [ ! -d "$CHANGES_DIR" ]; then
  echo "ERROR: Proposed changes directory '$CHANGES_DIR' does not exist" >&2
  echo '{"passed": false, "error": "proposed-changes directory not found", "results": []}' > "$OUTPUT_FILE"
  exit 1
fi

echo "Validating IaC files in $CHANGES_DIR..."

PASS=true
declare -a results=()

# ── YAML syntax validation ─────────────────────────────────────────────────
echo "Checking YAML files..."
while IFS= read -r -d '' yaml_file; do
  rel="${yaml_file#$CHANGES_DIR/}"
  if python3 -c "import yaml, sys; yaml.safe_load_all(open('$yaml_file'))" 2>/tmp/yaml_err; then
    results+=("{\"file\": \"$rel\", \"type\": \"yaml\", \"status\": \"pass\", \"message\": \"valid YAML\"}")
    echo "  ✓ $rel"
  else
    err=$(cat /tmp/yaml_err | head -1 | tr '"' "'")
    results+=("{\"file\": \"$rel\", \"type\": \"yaml\", \"status\": \"fail\", \"message\": \"$err\"}")
    echo "  ✗ $rel: $err"
    PASS=false
  fi
done < <(find "$CHANGES_DIR" -type f \( -name "*.yml" -o -name "*.yaml" \) -print0 2>/dev/null)

# ── JSON syntax validation ─────────────────────────────────────────────────
echo "Checking JSON files..."
while IFS= read -r -d '' json_file; do
  rel="${json_file#$CHANGES_DIR/}"
  if python3 -c "import json; json.load(open('$json_file'))" 2>/tmp/json_err; then
    results+=("{\"file\": \"$rel\", \"type\": \"json\", \"status\": \"pass\", \"message\": \"valid JSON\"}")
    echo "  ✓ $rel"
  else
    err=$(cat /tmp/json_err | head -1 | tr '"' "'")
    results+=("{\"file\": \"$rel\", \"type\": \"json\", \"status\": \"fail\", \"message\": \"$err\"}")
    echo "  ✗ $rel: $err"
    PASS=false
  fi
done < <(find "$CHANGES_DIR" -type f -name "*.json" -print0 2>/dev/null)

# ── Dockerfile linting (basic) ─────────────────────────────────────────────
echo "Checking Dockerfiles..."
while IFS= read -r -d '' df; do
  rel="${df#$CHANGES_DIR/}"
  issues=""

  # Check for root user
  if grep -q "^USER root" "$df" 2>/dev/null; then
    issues="$issues; runs as root"
  fi
  if ! grep -q "^USER " "$df" 2>/dev/null; then
    issues="$issues; no USER directive"
  fi
  # Check for latest tag in FROM
  if grep -qE "^FROM .+:latest" "$df" 2>/dev/null; then
    issues="$issues; uses :latest tag"
  fi
  # Check for HEALTHCHECK
  if ! grep -q "^HEALTHCHECK" "$df" 2>/dev/null; then
    issues="$issues; no HEALTHCHECK"
  fi

  if [ -z "$issues" ]; then
    results+=("{\"file\": \"$rel\", \"type\": \"dockerfile\", \"status\": \"pass\", \"message\": \"basic checks passed\"}")
    echo "  ✓ $rel"
  else
    msg="${issues:2}"  # strip leading "; "
    results+=("{\"file\": \"$rel\", \"type\": \"dockerfile\", \"status\": \"warn\", \"message\": \"$msg\"}")
    echo "  ~ $rel: $msg"
  fi
done < <(find "$CHANGES_DIR" -type f -name "Dockerfile*" -print0 2>/dev/null)

# ── Terraform validation (if terraform is installed) ───────────────────────
if command -v terraform &>/dev/null; then
  echo "Checking Terraform files..."
  tf_dirs=()
  while IFS= read -r -d '' tf_file; do
    dir=$(dirname "$tf_file")
    # only add unique dirs
    already=false
    for d in "${tf_dirs[@]+"${tf_dirs[@]}"}"; do
      [ "$d" = "$dir" ] && already=true && break
    done
    $already || tf_dirs+=("$dir")
  done < <(find "$CHANGES_DIR" -type f -name "*.tf" -print0 2>/dev/null)

  for dir in "${tf_dirs[@]+"${tf_dirs[@]}"}"; do
    rel_dir="${dir#$CHANGES_DIR/}"
    if terraform -chdir="$dir" validate -no-color 2>/tmp/tf_err; then
      results+=("{\"file\": \"$rel_dir\", \"type\": \"terraform\", \"status\": \"pass\", \"message\": \"terraform validate passed\"}")
      echo "  ✓ $rel_dir/ (terraform validate)"
    else
      err=$(cat /tmp/tf_err | head -3 | tr '"' "'" | tr '\n' ' ')
      results+=("{\"file\": \"$rel_dir\", \"type\": \"terraform\", \"status\": \"fail\", \"message\": \"$err\"}")
      echo "  ✗ $rel_dir: $err"
      PASS=false
    fi
  done
else
  echo "  (terraform not installed — skipping .tf validation)"
fi

# ── Shell script linting (if shellcheck is installed) ─────────────────────
if command -v shellcheck &>/dev/null; then
  echo "Checking shell scripts..."
  while IFS= read -r -d '' sh_file; do
    rel="${sh_file#$CHANGES_DIR/}"
    if shellcheck -S warning "$sh_file" 2>/tmp/sc_err; then
      results+=("{\"file\": \"$rel\", \"type\": \"shell\", \"status\": \"pass\", \"message\": \"shellcheck passed\"}")
      echo "  ✓ $rel"
    else
      err=$(cat /tmp/sc_err | head -1 | tr '"' "'")
      results+=("{\"file\": \"$rel\", \"type\": \"shell\", \"status\": \"warn\", \"message\": \"$err\"}")
      echo "  ~ $rel: $err"
    fi
  done < <(find "$CHANGES_DIR" -type f -name "*.sh" -print0 2>/dev/null)
fi

# ── Write results JSON ─────────────────────────────────────────────────────
python3 << PYEOF
import json, datetime, os

results_raw = """${results[*]+"${results[*]}"}"""
results = []
if results_raw.strip():
    for item in results_raw.split('\n'):
        item = item.strip()
        if item.startswith('{'):
            try:
                results.append(json.loads(item))
            except json.JSONDecodeError:
                pass

passed = $( [ "$PASS" = "true" ] && echo "True" || echo "False" )
output = {
    "validated_at": datetime.datetime.utcnow().isoformat() + "Z",
    "passed": passed,
    "total_checked": len(results),
    "failures": len([r for r in results if r.get("status") == "fail"]),
    "warnings": len([r for r in results if r.get("status") == "warn"]),
    "results": results
}

os.makedirs(os.path.dirname(os.path.abspath("${OUTPUT_FILE}")), exist_ok=True)
with open("${OUTPUT_FILE}", "w") as f:
    json.dump(output, f, indent=2)

print(f"Validation complete: {output['failures']} failures, {output['warnings']} warnings")
PYEOF

if [ "$PASS" = "true" ]; then
  echo "All validations passed."
  exit 0
else
  echo "Validation FAILED — see $OUTPUT_FILE for details."
  exit 1
fi
