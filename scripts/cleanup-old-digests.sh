#!/usr/bin/env bash
# cleanup-old-digests.sh
# Remove daily digest markdown files and history archives older than 90 days.
# Run manually or schedule via cron: 0 3 * * 0 /path/to/cleanup-old-digests.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
RETENTION_DAYS="${1:-90}"

echo "Cleaning up digests older than ${RETENTION_DAYS} days..."

# Remove old daily digest markdown files
find "${REPO_ROOT}/digests" -maxdepth 1 -name "*.md" -mtime "+${RETENTION_DAYS}" -print -delete

# Remove old weekly rollup markdown files
find "${REPO_ROOT}/digests/weekly" -maxdepth 1 -name "*.md" -mtime "+${RETENTION_DAYS}" -print -delete

# Remove old history archives
find "${REPO_ROOT}/data/history" -maxdepth 1 -name "*.json" -mtime "+${RETENTION_DAYS}" -print -delete

echo "Cleanup complete."
