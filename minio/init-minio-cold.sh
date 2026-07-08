#!/bin/sh
set -e

mc alias set coldlocal http://minio-cold:9000 "${MINIO_COLD_ROOT_USER}" "${MINIO_COLD_ROOT_PASSWORD}"

# ── Bucket ─────────────────────────────────────────────────
mc mb --ignore-existing coldlocal/archive
echo "[OK] Bucket archive créé sur minio-cold"
