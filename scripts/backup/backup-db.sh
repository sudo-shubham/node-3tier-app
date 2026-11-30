#!/usr/bin/env bash
set -euo pipefail

# Daily PostgreSQL backup script to AWS S3
PGHOST="${PGHOST:-localhost}"
PGPORT="${PGPORT:-5432}"
PGDATABASE="${PGDATABASE:-appdb}"
PGUSER="${PGUSER:-appuser}"
export PGPASSWORD="${PGPASSWORD:-apppassword}"

S3_BUCKET="${S3_BUCKET:-node-3tier-prod-backups}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUT_FILE="/tmp/db-backup-${STAMP}.sql.gz"

echo "[$(date -u +%FT%TZ)] Starting backup of ${PGDATABASE}@${PGHOST}:${PGPORT}..."
pg_dump -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$PGDATABASE" | gzip > "$OUT_FILE"

aws s3 cp "$OUT_FILE" "s3://${S3_BUCKET}/daily/${STAMP}.sql.gz"
rm -f "$OUT_FILE"

echo "[$(date -u +%FT%TZ)] Backup uploaded to s3://${S3_BUCKET}/daily/${STAMP}.sql.gz"
