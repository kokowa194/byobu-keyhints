#!/usr/bin/env bash
# Append one block to byobu's .tmux.conf that sources plugin.tmux. Idempotent.
#
# Usage: ./install.sh [--with-rgb-fix | --no-rgb-fix]
#   The optional rgb-garbage fix (escape-time 50) is asked about interactively (default "no").
#   Pass a flag to skip the question; without a terminal the default is "no".
set -euo pipefail

# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

readonly MARK_BEGIN="# >>> byobu-keyhints >>>"
readonly MARK_END="# <<< byobu-keyhints <<<"
# This project was called byobu-plugin-mine before v0.1.0 was published.
readonly LEGACY_MARK_BEGIN="# >>> byobu-plugin-mine >>>"
PLUGIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly PLUGIN_DIR

# yes_no <flag-given: yes|no|""> <prompt>: flag > prompt > default (no).
yes_no() {
  case "$1" in
    yes) return 0 ;;
    no) return 1 ;;
  esac
  [ -t 0 ] || return 1
  local answer
  read -r -p "$2 [y/N] " answer
  [[ "$answer" =~ ^[Yy] ]]
}

RGB_FLAG=""
for arg in "$@"; do
  case "$arg" in
    --with-rgb-fix) RGB_FLAG=yes ;;
    --no-rgb-fix) RGB_FLAG=no ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

CONF="$(config_dir)/.tmux.conf"
mkdir -p "$(dirname "$CONF")"
touch "$CONF"

if grep -qF "$MARK_BEGIN" "$CONF"; then
  echo "Already installed: $CONF"
  echo "To change options, run ./uninstall.sh and then ./install.sh again."
  exit 0
fi

if grep -qF "$LEGACY_MARK_BEGIN" "$CONF"; then
  echo "An old byobu-plugin-mine block is in $CONF." >&2
  echo "Run ./uninstall.sh first (it removes the old block too), then ./install.sh again." >&2
  exit 1
fi

RGB_FIX=0
if yes_no "$RGB_FLAG" "Also enable the rgb-garbage fix (escape-time 50)? Only needed if junk like 11;rgb:... shows up at the prompt."; then RGB_FIX=1; fi

# Nothing to protect in an empty file, so skip the backup (and avoid piling up 0-byte .bak files).
if [ -s "$CONF" ]; then cp "$CONF" "$CONF.bak-$(date +%Y%m%d%H%M%S)"; fi
{
  echo "$MARK_BEGIN"
  if [ "$RGB_FIX" -eq 1 ]; then echo "set -g @byobu_fix_osc_garbage 1"; fi
  echo "source-file -q \"$PLUGIN_DIR/plugin.tmux\""
  echo "$MARK_END"
} >> "$CONF"

echo "Installed: $CONF (rgb-garbage fix: $([ "$RGB_FIX" -eq 1 ] && echo on || echo off))"
echo "Press F5 inside byobu to apply (newly started byobu sessions pick it up automatically)."
