#!/usr/bin/env bash
# Never touches your running byobu: starts tmux servers on private sockets.
#   bash tests/run.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOCK="bpm-test-$$"
OUTER="bpm-outer-$$"
TPM_SOCK="bpm-tpm-$$"
TMPHOME="$(mktemp -d)"
pass=0; fail=0

t()  { env -u TMUX tmux -L "$SOCK" "$@"; }
to() { env -u TMUX tmux -L "$OUTER" "$@"; }
tt() { env -u TMUX tmux -L "$TPM_SOCK" "$@"; }
cleanup() { t kill-server 2>/dev/null; to kill-server 2>/dev/null; tt kill-server 2>/dev/null; rm -rf "$TMPHOME"; }
trap cleanup EXIT

check() { # check <description> <expected substring> <actual value>
  if [[ "$3" == *"$2"* ]]; then pass=$((pass+1)); echo "ok   - $1"
  else fail=$((fail+1)); echo "FAIL - $1"; echo "       expected: *$2*"; echo "       actual:   $3"; fi
}
check_eq() {
  if [[ "$3" == "$2" ]]; then pass=$((pass+1)); echo "ok   - $1"
  else fail=$((fail+1)); echo "FAIL - $1"; echo "       expected: $2"; echo "       actual:   $3"; fi
}
hint() { t display -p -t t '#{E:@byobu_hint}'; }

echo "# Loading the config"
t -f /dev/null new -d -s t -x 200 -y 40
t set -g prefix C-a                         # same prefix as byobu
t set -g status-right 'BYOBU_RIGHT'          # stand-in for byobu's status-right
t source-file "$ROOT/plugin.tmux"
t source-file "$ROOT/plugin.tmux"            # sourcing twice must not duplicate
check_eq "hint is prepended to status-right exactly once" '#{E:@byobu_hint}BYOBU_RIGHT' "$(t show -gv status-right)"
check_eq "escape-time is not 50 by default" "0" "$(t show -sv escape-time | grep -c '^50$')"
t set -g @byobu_fix_osc_garbage 1
t source-file "$ROOT/plugin.tmux"
check_eq "escape-time becomes 50 when @byobu_fix_osc_garbage is 1" "50" "$(t show -sv escape-time)"
check_eq "hint is still prepended exactly once after re-sourcing" '#{E:@byobu_hint}BYOBU_RIGHT' "$(t show -gv status-right)"

echo "# Hint per situation"
check "single pane: split hint"           "Ctrl+F2:Split left/right" "$(hint)"
check "single pane, one window: scroll and rename" "F2:New window F7:Scroll F8:Rename" "$(hint)"
t new-window -d -t t:1                      # explicit session:index; a bare "t" is ambiguous
check_eq "a second window exists" "2" "$(t display -p -t t '#{session_windows}')"
check "single pane, two windows: switch instead of scroll" "F2:New window F3/F4:Switch window F8:Rename" "$(hint)"
t kill-window -t t:1
t split-window -h -t t
check "several panes: move hint"          "Shift+Arrows:Move"        "$(hint)"
check "several panes: prefix is spelled out" "Ctrl+a then Ctrl+Arrows:Resize" "$(hint)"
t resize-pane -Z -t t
check "zoomed"                              "[Zoomed] Shift+F11:Unzoom" "$(hint)"
t resize-pane -Z -t t
t setw -t t synchronize-panes on
check "sync-panes shows a warning"        "WARNING: typing goes to ALL panes" "$(hint)"
t setw -t t synchronize-panes off
t copy-mode -t t
check "copy mode"                           "Space:Select"             "$(hint)"
t send-keys -t t -X cancel
t set -g @byobu_hint_enabled 0
check_eq "hint is empty when disabled"        ""                 "$(hint)"
t set -g @byobu_hint_enabled 1

echo "# Real client rendering (prefix state, H key)"
# Attach to the inner server from a pane of an outer tmux so a real status bar is drawn
to -f /dev/null new -d -s o -x 200 -y 12 "env -u TMUX tmux -L $SOCK attach -t t"
for _ in $(seq 50); do [ -n "$(t list-clients -F '#{client_name}')" ] && break; sleep 0.1; done
client="$(t list-clients -F '#{client_name}' | head -1)"
check "inner client attached" "/" "$client"
to send-keys -t o C-a; sleep 0.3
check "prefix hint shown while the prefix is held" "[Ctrl+a] %:Split left/right" "$(t list-clients -t t -F '#{E:@byobu_hint}')"   # display -p -c fails on tmux 3.2a
echo "       bottom row: $(to capture-pane -p -t o | tail -1 | sed 's/ *$//')"
to send-keys -t o H; sleep 0.3
check_eq "prefix + H turns the hint off" "0" "$(t show -gv @byobu_hint_enabled)"
to send-keys -t o C-a H; sleep 0.3
check_eq "prefix + H again turns it back on" "1" "$(t show -gv @byobu_hint_enabled)"

echo "# Short text on a narrow terminal (real client)"
# Formats are evaluated for the attached client so client_width is set (two panes here).
ch() { t list-clients -t t -F "$1"; }
kind() { [[ "$(ch '#{E:@byobu_hint}')" == *"$1"* ]] && echo long || echo short; }
# 200 - reserve - window list is a 3-digit room against a 2-digit text length: a string
# comparison would get this wrong and pick the short text.
check_eq "200 columns: several panes shows the long text" "long" "$(kind 'Ctrl+a then Ctrl+Arrows:Resize')"
# Exact boundary: set the reserve so the long text fits with 0 columns to spare, then 1 short.
width="$(ch '#{client_width}')"
winlist="$(ch '#{n:#{W:#{E:window-status-format} }}')"
len="$(ch '#{n:#{E:@byobu_hint_panes}}')"
t set -g @byobu_hint_reserve "$((width - winlist - len))"
check_eq "boundary: exactly enough room keeps the long text" "long" "$(kind 'Ctrl+a then Ctrl+Arrows:Resize')"
t set -g @byobu_hint_reserve "$((width - winlist - len + 1))"
check_eq "boundary: one column short switches to the short text" "short" "$(kind 'Ctrl+a then Ctrl+Arrows:Resize')"
# Same boundary for the short text: 0 columns to spare keeps it, 1 short hides the hint.
short_len="$(ch '#{n:#{E:@byobu_hint_panes_short}}')"
t set -g @byobu_hint_reserve "$((width - winlist - short_len))"
check_eq "boundary: the short text with exactly enough room" "Shift+Arrows:Move Shift+F11:Zoom Ctrl+F6:Close" "$(ch '#{E:@byobu_hint_text}')"
t set -g @byobu_hint_reserve "$((width - winlist - short_len + 1))"
check_eq "boundary: when not even the short text fits, nothing is shown (no style, no space)" "" "$(ch '#{E:@byobu_hint}')"
t setw -t t synchronize-panes on
check "...but the all-panes warning is shown at any width" "WARNING: typing goes to ALL panes" "$(ch '#{E:@byobu_hint}')"
t setw -t t synchronize-panes off
t resize-pane -Z -t t
check "...and so is the zoom hint" "[Zoomed] Shift+F11:Unzoom" "$(ch '#{E:@byobu_hint}')"
t resize-pane -Z -t t
t set -g @byobu_hint_reserve 70
to resize-window -t o -x 130; sleep 0.3   # room 130-70-winlist: short texts fit, long ones do not
check_eq "inner client follows the outer width" "130" "$(ch '#{client_width}')"
check "130 columns: several panes shows the short text" "Shift+Arrows:Move Shift+F11:Zoom Ctrl+F6:Close" "$(ch '#{E:@byobu_hint}')"
t copy-mode -t t
check "130 columns: copy mode shows the short text" "[Copy] Space:Select Enter:Copy" "$(ch '#{E:@byobu_hint}')"
t send-keys -t t -X cancel
to send-keys -t o C-a; sleep 0.3
check "130 columns: prefix shows the short text" "[Ctrl+a] %/|:Split z:Zoom" "$(ch '#{E:@byobu_hint}')"
t switch-client -c "$client" -T root        # leave the prefix table directly, no key timing
check_eq "prefix is released" "0" "$(ch '#{client_prefix}')"
t kill-pane -t t:0.1
check "130 columns: single pane shows the short text" "Ctrl+F2/Shift+F2:Split F2:New window" "$(ch '#{E:@byobu_hint}')"
to kill-server 2>/dev/null

echo "# tpm entry point (byobu-keyhints.tmux)"
# Loads the plugin the way tpm does (scripts/source_plugins.sh): from inside the server,
# try to execute every *.tmux file in the top directory and ignore failures. run-shell sets
# TMUX, so the bare `tmux` in byobu-keyhints.tmux reaches this server. tests/tpm.sh repeats
# this with a real tpm.
# The trailing `true` matters: executing the non-executable plugin.tmux fails with 126, and
# run-shell would show that exit status in view mode, which the hint then reports as copy mode.
tpm_load() { tt run-shell "for f in '$ROOT'/*.tmux; do [ -f \"\$f\" ] || continue; \"\$f\" >/dev/null 2>&1; done; true"; }
tt -f /dev/null new -d -s t -x 200 -y 40
tt set -g prefix C-a
tt set -g status-right 'BYOBU_RIGHT'
tpm_load; tpm_load                          # tpm runs again on every config reload
check_eq "tpm: hint is prepended to status-right exactly once" '#{E:@byobu_hint}BYOBU_RIGHT' "$(tt show -gv status-right)"
check "tpm: single pane shows the split hint" "Ctrl+F2:Split left/right" "$(tt display -p -t t '#{E:@byobu_hint}')"
check_eq "tpm: escape-time is not 50 by default" "0" "$(tt show -sv escape-time | grep -c '^50$')"
tt set -g @byobu_fix_osc_garbage 1
tpm_load
check_eq "tpm: escape-time becomes 50 when @byobu_fix_osc_garbage is 1" "50" "$(tt show -sv escape-time)"
tt kill-server 2>/dev/null

echo "# ASCII only in tmux config"
# Wide characters break status-bar width math, so .tmux files must stay ASCII.
non_ascii="$(grep -nP '[^\x00-\x7F]' "$ROOT"/plugin.tmux "$ROOT"/conf/*.tmux | head -3)"
check_eq "no non-ASCII character in plugin.tmux / conf/*.tmux" "" "$non_ascii"

echo "# install.sh / uninstall.sh"
export BYOBU_CONFIG_DIR="$TMPHOME/byobu"
mkdir -p "$BYOBU_CONFIG_DIR"; echo "set -g mouse on" > "$BYOBU_CONFIG_DIR/.tmux.conf"
# stdin is /dev/null so install.sh never waits at its y/N prompt, even when run from a terminal
bash "$ROOT/install.sh" </dev/null >/dev/null; bash "$ROOT/install.sh" </dev/null >/dev/null
check_eq "running install twice leaves one block" "1" "$(grep -c '>>> byobu-keyhints' "$BYOBU_CONFIG_DIR/.tmux.conf")"
check_eq "no terminal and no flag: rgb fix is off" "0" "$(grep -c '@byobu_fix_osc_garbage' "$BYOBU_CONFIG_DIR/.tmux.conf")"
check "sources the absolute path of plugin.tmux" "source-file -q \"$ROOT/plugin.tmux\"" "$(cat "$BYOBU_CONFIG_DIR/.tmux.conf")"
check "creates a backup when .tmux.conf has content" ".tmux.conf.bak-" "$(ls -a "$BYOBU_CONFIG_DIR")"
bash "$ROOT/uninstall.sh" >/dev/null
check_eq "uninstall restores the original content" "set -g mouse on" "$(cat "$BYOBU_CONFIG_DIR/.tmux.conf")"
bash "$ROOT/install.sh" --with-rgb-fix </dev/null >/dev/null
check "--with-rgb-fix writes the option" "set -g @byobu_fix_osc_garbage 1" "$(cat "$BYOBU_CONFIG_DIR/.tmux.conf")"
bash "$ROOT/uninstall.sh" >/dev/null
check_eq "uninstall also removes the option line" "set -g mouse on" "$(cat "$BYOBU_CONFIG_DIR/.tmux.conf")"
bash "$ROOT/install.sh" --no-rgb-fix </dev/null >/dev/null
check_eq "--no-rgb-fix does not write the option" "0" "$(grep -c '@byobu_fix_osc_garbage' "$BYOBU_CONFIG_DIR/.tmux.conf")"
bash "$ROOT/uninstall.sh" >/dev/null
check_eq "bad option is rejected" "2" "$(bash "$ROOT/install.sh" --bogus </dev/null >/dev/null 2>&1; echo $?)"
# An empty (or missing) .tmux.conf has nothing worth backing up.
: > "$BYOBU_CONFIG_DIR/.tmux.conf"; rm -f "$BYOBU_CONFIG_DIR"/.tmux.conf.bak-*
bash "$ROOT/install.sh" </dev/null >/dev/null
backups=("$BYOBU_CONFIG_DIR"/.tmux.conf.bak-*)   # unmatched glob stays literal, so test the first entry
[ -e "${backups[0]}" ] || backups=()
check_eq "no backup is made for an empty .tmux.conf" "0" "${#backups[@]}"
bash "$ROOT/uninstall.sh" >/dev/null
# A block written under the old name (byobu-plugin-mine) must still be removable,
# and install.sh must not stack a second block on top of it.
printf '%s\n' "set -g mouse on" "# >>> byobu-plugin-mine >>>" 'source-file -q "/old/plugin.tmux"' "# <<< byobu-plugin-mine <<<" > "$BYOBU_CONFIG_DIR/.tmux.conf"
check_eq "install refuses while an old-name block exists" "1" "$(bash "$ROOT/install.sh" </dev/null >/dev/null 2>&1; echo $?)"
bash "$ROOT/uninstall.sh" >/dev/null
check_eq "uninstall removes an old-name block" "set -g mouse on" "$(cat "$BYOBU_CONFIG_DIR/.tmux.conf")"

echo "# windows.tmux left by older versions (--with-layout, removed after v0.2.0)"
export HOME="$TMPHOME/home"; mkdir -p "$HOME"   # the legacy line embeds $HOME
: > "$BYOBU_CONFIG_DIR/.tmux.conf"
legacy="new-session -c $HOME ; split-window -h -c $HOME ; split-window -v -c $HOME ; select-pane -t 0 ; split-window -v -c $HOME ; select-pane -t 0"
echo "$legacy" > "$BYOBU_CONFIG_DIR/windows.tmux"
check_eq "install no longer accepts --with-layout" "2" "$(bash "$ROOT/install.sh" --with-layout </dev/null >/dev/null 2>&1; echo $?)"
bash "$ROOT/install.sh" </dev/null >/dev/null
check_eq "install leaves an existing windows.tmux alone" "$legacy" "$(cat "$BYOBU_CONFIG_DIR/windows.tmux")"
bash "$ROOT/uninstall.sh" >/dev/null
check_eq "uninstall empties the 2x2 windows.tmux an older install.sh wrote" "0" "$(wc -c < "$BYOBU_CONFIG_DIR/windows.tmux" | tr -d ' ')"
echo "set-option -g status off" > "$BYOBU_CONFIG_DIR/windows.tmux"   # a windows.tmux the user wrote
bash "$ROOT/install.sh" </dev/null >/dev/null
bash "$ROOT/uninstall.sh" >/dev/null
check_eq "uninstall leaves a user's windows.tmux alone" "set-option -g status off" "$(cat "$BYOBU_CONFIG_DIR/windows.tmux")"

echo
echo "Result: $pass passed / $fail failed"
[ "$fail" -eq 0 ]
