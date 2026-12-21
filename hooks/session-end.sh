#!/usr/bin/env bash
# SessionEnd hook: delete this session's per-session temp files written by the other hooks.
set -u

session_id=$(jq -r '.session_id // empty')
[ -n "$session_id" ] || exit 0

rm -f "${TMPDIR:-/tmp}"/codex-*-"${session_id}"
