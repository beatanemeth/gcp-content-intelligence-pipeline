#!/usr/bin/env bash
# Upload the Wix exports to the data bucket: each group's files to
# raw/<group>/<upload-date>/, then its empty _READY marker. The marker starts the
# function, which cleans the group and loads it into the staging tables.
#
# When: after terraform apply, by hand or in the Deploy workflow. It changes the
# cloud, so it never runs in the checks workflow.
#
# Usage, from any folder (the data folder is relative to the repository root):
#   scripts/upload_data.sh [data folder]    # default: data/dummy_raw; the real export: data/raw
#
# Safe to run again: the same day's files and marker are overwritten, and the
# loads replace the rows.

set -euo pipefail # stop at the first error, an unset variable or a failed pipe

cd "$(dirname "$0")/.."

DATA_DIR="${1:-data/dummy_raw}"
# Not GROUPS: bash keeps the user's group IDs in GROUPS and ignores assignments to it.
DATA_GROUPS=(articles blogs)
# UTC, as the function's event times; one folder per upload day keeps old uploads.
UPLOAD_DATE="$(date -u +%F)"

for group in "${DATA_GROUPS[@]}"; do
    if [[ ! -d "$DATA_DIR/$group" ]]; then
        echo "Missing folder: $DATA_DIR/$group" >&2
        exit 1
    fi
done

# The bucket name comes from Terraform, so its random suffix is never typed by hand.
BUCKET="$(terraform -chdir=terraform/envs/dev output -raw data_bucket_name)"

for group in "${DATA_GROUPS[@]}"; do
    target="gs://$BUCKET/raw/$group/$UPLOAD_DATE"
    gcloud storage cp "$DATA_DIR/$group"/*.json "$target/"
    # Its own command: gcloud storage cp uploads several files in parallel, in no
    # fixed order, so a marker in the same command could land before a data file.
    gcloud storage cp - "$target/_READY" </dev/null
    echo "Uploaded $group to $target/"
done
