#!/usr/bin/env bash
# scan-infra.sh — Discovers infrastructure files in a project directory
# Usage: scan-infra.sh <scan_dir> <output_json>
set -euo pipefail

SCAN_DIR="${1:-.}"
OUTPUT_FILE="${2:-workspace/infra-manifest.json}"

if [ ! -d "$SCAN_DIR" ]; then
  echo "ERROR: Scan directory '$SCAN_DIR' does not exist" >&2
  exit 1
fi

echo "Scanning $SCAN_DIR for infrastructure files..."

# Use Python to do the full scan and emit JSON cleanly
python3 << PYEOF
import os, json, datetime, subprocess

scan_dir = "${SCAN_DIR}"
output_file = "${OUTPUT_FILE}"

def find_files(base, patterns):
    """Walk base directory and return files matching any name pattern."""
    found = []
    for root, dirs, files in os.walk(base):
        # Skip hidden dirs and common noise
        dirs[:] = [d for d in dirs if not d.startswith('.') or d in ['.github']]
        for name in files:
            full = os.path.join(root, name)
            rel  = os.path.relpath(full, base)
            for pat in patterns:
                if pat in name or name == pat:
                    try:
                        size = os.path.getsize(full)
                    except OSError:
                        size = 0
                    found.append({"path": rel, "size_bytes": size})
                    break
    return found

def find_files_by_ext(base, extensions):
    found = []
    for root, dirs, files in os.walk(base):
        dirs[:] = [d for d in dirs if not d.startswith('.') or d in ['.github']]
        for name in files:
            if any(name.endswith(ext) for ext in extensions):
                full = os.path.join(root, name)
                rel  = os.path.relpath(full, base)
                try:
                    size = os.path.getsize(full)
                except OSError:
                    size = 0
                found.append({"path": rel, "size_bytes": size})
    return found

def find_k8s(base):
    """Find YAML files that look like Kubernetes manifests."""
    found = []
    k8s_kinds = {'Deployment', 'Service', 'Pod', 'ConfigMap', 'StatefulSet',
                 'DaemonSet', 'Ingress', 'Namespace', 'Secret', 'HorizontalPodAutoscaler'}
    for root, dirs, files in os.walk(base):
        dirs[:] = [d for d in dirs if not d.startswith('.') or d in ['.github']]
        for name in files:
            if name.endswith(('.yaml', '.yml')):
                full = os.path.join(root, name)
                try:
                    with open(full, 'r', errors='replace') as fh:
                        content = fh.read(2000)
                    if any(f'kind: {k}' in content for k in k8s_kinds):
                        rel = os.path.relpath(full, base)
                        found.append({"path": rel, "size_bytes": os.path.getsize(full)})
                except OSError:
                    pass
    return found

def find_ci(base):
    found = []
    for root, dirs, files in os.walk(base):
        dirs[:] = [d for d in dirs if not d.startswith('.') or d in ['.github', '.circleci']]
        rel_root = os.path.relpath(root, base)
        for name in files:
            full = os.path.join(root, name)
            rel  = os.path.relpath(full, base)
            if '.github/workflows' in rel and name.endswith(('.yml', '.yaml')):
                found.append({"path": rel, "size_bytes": os.path.getsize(full)})
            elif '.circleci' in rel and name == 'config.yml':
                found.append({"path": rel, "size_bytes": os.path.getsize(full)})
            elif name == 'Jenkinsfile':
                found.append({"path": rel, "size_bytes": os.path.getsize(full)})
    return found

manifest = {
    "scanned_at": datetime.datetime.utcnow().isoformat() + "Z",
    "scan_dir": scan_dir,
    "files": {
        "dockerfiles":     find_files(scan_dir, ['Dockerfile', 'dockerfile']),
        "compose_files":   find_files(scan_dir, ['docker-compose.yml', 'docker-compose.yaml', 'compose.yml', 'compose.yaml']),
        "terraform_files": find_files_by_ext(scan_dir, ['.tf', '.tfvars']),
        "ci_files":        find_ci(scan_dir),
        "k8s_files":       find_k8s(scan_dir),
        "makefiles":       find_files(scan_dir, ['Makefile', 'makefile', 'GNUmakefile']),
        "shell_scripts":   find_files_by_ext(scan_dir, ['.sh']),
        "env_files":       find_files(scan_dir, ['.env', '.env.local', '.env.production']),
        "ansible_files":   find_files(scan_dir, ['playbook.yml', 'playbook.yaml', 'site.yml', 'site.yaml']),
    }
}

total = sum(len(v) for v in manifest["files"].values())
manifest["total_files_found"] = total

os.makedirs(os.path.dirname(os.path.abspath(output_file)), exist_ok=True)
with open(output_file, 'w') as f:
    json.dump(manifest, f, indent=2)

print(f"Found {total} infrastructure files across {len(manifest['files'])} categories")
print(f"Manifest written to: {output_file}")
for category, files in manifest["files"].items():
    if files:
        print(f"  {category}: {len(files)} file(s)")
PYEOF
