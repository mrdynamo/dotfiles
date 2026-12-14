#!/usr/bin/env bash
# Point Claude Code's auto memory for home-ops at the private repo, so the same
# memory is used on every machine (synced by devup / notesync).
#
# Claude Code keeps auto memory per machine under ~/.claude/projects/<encoded path>/,
# and the encoded path differs between macOS and WSL. autoMemoryDirectory in the
# project's machine-local .claude/settings.local.json (ignored by git) overrides it.
#
# That file is Claude Code's own state (it appends permission rules), so it is not
# a chezmoi target: this script sets only the one key and leaves the rest alone.
# It runs on every apply (run_after_, not run_onchange_) so a machine that clones
# home-ops or the private repo after chezmoi init still gets the setting. Until the
# private clone exists it does nothing, so Claude never creates the memory folder
# where devup is about to clone.
set -euo pipefail

HOME_OPS="${HOME}/dev/home-ops"
PRIVATE_DIR="${HOME_OPS}/.private/home-ops-private"
MEMORY_DIR="~/dev/home-ops/.private/home-ops-private/claude/memory" # literal ~/, as Claude Code expects
SETTINGS="${HOME_OPS}/.claude/settings.local.json"
# Backups go outside the repo: a *.bak next to the file would not match the
# **/.claude/settings.local.json ignore rule and could be committed.
BACKUP_DIR="${XDG_STATE_HOME:-${HOME}/.local/state}/claude-settings-backups"

# Work machines (no home-ops) and machines without the private clone yet: nothing to do.
[ -d "${PRIVATE_DIR}/.git" ] || exit 0

if command -v jq >/dev/null 2>&1; then
  JQ="$(command -v jq)"
elif [ -x "${HOME}/.local/share/mise/shims/jq" ]; then
  JQ="${HOME}/.local/share/mise/shims/jq"
else
  echo "set-home-ops-claude-memory: jq not found; skipping" >&2
  exit 0
fi

mkdir -p "${HOME_OPS}/.claude"
if [ ! -f "${SETTINGS}" ]; then
  umask 077
  "${JQ}" -n --arg d "${MEMORY_DIR}" '{autoMemoryDirectory: $d}' >"${SETTINGS}"
  echo "set-home-ops-claude-memory: created ${SETTINGS}"
  exit 0
fi

if ! "${JQ}" empty "${SETTINGS}" >/dev/null 2>&1; then
  echo "set-home-ops-claude-memory: ${SETTINGS} is not valid JSON; refusing to modify" >&2
  exit 0
fi

# Already set: stay quiet, since this runs on every apply.
[ "$("${JQ}" -r '.autoMemoryDirectory // empty' "${SETTINGS}")" = "${MEMORY_DIR}" ] && exit 0

TMP="$(mktemp "${SETTINGS}.XXXXXX")"
trap 'rm -f "${TMP}"' EXIT
"${JQ}" --arg d "${MEMORY_DIR}" '. + {autoMemoryDirectory: $d}' "${SETTINGS}" >"${TMP}"
mkdir -p "${BACKUP_DIR}"
cp -p "${SETTINGS}" "${BACKUP_DIR}/home-ops-settings.local.json.$(date +%Y%m%d-%H%M%S)"
chmod 600 "${TMP}"
mv "${TMP}" "${SETTINGS}"
trap - EXIT
echo "set-home-ops-claude-memory: set autoMemoryDirectory in ${SETTINGS}"
