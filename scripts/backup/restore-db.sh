#!/usr/bin/env bash
set -euo pipefail

BACKUP_KEY="${1:-}"
if [[ -z "$BACKUP_KEY" ]]; then
  echo "Usage: $0 <s3-key-e.g.-daily/20261130T020000Z.sql.gz>" >&2
  exit 1
fi

PGHOST="${PGHOST:-localhost}"
PGPORT="${PGPORT:-5432}"
PGDATABASE="${PGDATABASE:-appdb}"
PGUSER="${PGUSER:-appuser}"
export PGPASSWORD="${PGPASSWORD:-apppassword}"

S3_BUCKET="${S3_BUCKET:-node-3tier-prod-backups}"
TMP_FILE="/tmp/restore-$(basename "$BACKUP_KEY")"

echo "Downloading s3://${S3_BUCKET}/${BACKUP_KEY}..."
aws s3 cp "s3://${S3_BUCKET}/${BACKUP_KEY}" "$TMP_FILE"

echo "Restoring into ${PGDATABASE}@${PGHOST}:${PGPORT}..."
gunzip -c "$TMP_FILE" | psql -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$PGDATABASE"
rm -f "$TMP_FILE"

echo "Restore completed."
