#!/usr/bin/env bash
set -euo pipefail
stats=${BISFIT_SIM_STATS:?}
if [[ -s "$stats" ]]; then
    awk '{ hits += $1; misses += $2 }
        END { printf "측정 요청 재사용 %d건, 신규 측정 %d건\n", hits, misses }' "$stats"
else
    echo "이 작업에서 실행한 시뮬레이션 요청은 없습니다."
fi | tee -a "${GITHUB_STEP_SUMMARY:?}"
