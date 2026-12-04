#!/usr/bin/env bash
set -euo pipefail
stats=${BISFIT_SIM_STATS:?}
if [[ -s "$stats" ]]; then
    awk '{ hits += $1; misses += $2 }
        END { printf "Simulation requests: %d reused, %d newly measured.\n", hits, misses }' "$stats"
else
    echo "No simulator requests in this job."
fi | tee -a "${GITHUB_STEP_SUMMARY:?}"
