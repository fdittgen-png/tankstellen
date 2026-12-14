#!/usr/bin/env bash
# Copyright (c) 2026 Florian DITTGEN
# SPDX-License-Identifier: AGPL-3.0-or-later

# stdout is the run ID consumed by deploy.yml. Keep diagnostics on stderr.
set -euo pipefail
: "${SOURCE_SHA:?missing source commit}" "${SOURCE_TAG:?missing source tag}"
# Allow for the CI critical path (15 + 80 + 15 + 15 minutes) and queues.
readonly wait_minutes=150
readonly deadline=$((SECONDS + wait_minutes * 60))
while true; do
  run=$(gh run list --workflow ci.yml --event push --commit "$SOURCE_SHA" \
    --limit 50 --json databaseId,status,conclusion,headBranch \
    | jq -c --arg tag "$SOURCE_TAG" '[.[] | select(.headBranch == $tag)][0]')
  IFS='|' read -r id status conclusion < <(
    jq -r '[.databaseId, .status, .conclusion] | join("|")' <<< "$run"
  )
  if [[ "$status" == completed ]]; then
    if [[ "$conclusion" != success || ! "$id" =~ ^[0-9]+$ ]]; then
      echo "::error::CI run $id for $SOURCE_TAG concluded $conclusion. Upload stopped." >&2
      exit 1
    fi
    echo "$id"
    exit 0
  fi
  if (( SECONDS >= deadline )); then
    echo "::error::CI for $SOURCE_TAG ($SOURCE_SHA) did not finish in $wait_minutes minutes. Last run: ${id:-none} (${status:-not found})." >&2
    exit 1
  fi
  echo "Waiting for $SOURCE_TAG CI: ${id:-not found} ${status:-} ($SECONDS s elapsed)" >&2
  sleep 60
done
