# Show context-sensitive shortcut hints at the left edge of the right status bar.
#
# Design: no shell scripts. Everything is built from tmux format conditionals.
#   -> zero process-spawn cost, and the hint switches the instant a key is pressed.
#
# Key choice (Windows Terminal + WSL):
#   byobu keys that Windows Terminal grabs by default are NOT shown as hints.
#     Alt+Shift+Arrows ... taken by WT pane resize -> hint "Ctrl+a then Ctrl+Arrows" instead
#     Alt+Arrows       ... may be taken by WT pane focus movement
#
# Wording: split-window -h puts panes side by side (left/right), -v stacks them
#   (top/bottom). "vertical/horizontal split" is read both ways by different
#   people, so the hints describe the resulting layout instead.
#
# All text here is plain ASCII on purpose (wide characters break status-bar width
# math). tests/run.sh fails if a non-ASCII character sneaks into any .tmux file.
# Keys are spelled out (Ctrl+, Shift+, Alt+) rather than tmux notation (C-, S-, M-).

# ---- Settings (override in ~/.config/byobu/.tmux.conf, after the plugin block) ----
set -g @byobu_hint_enabled 1
set -g @byobu_hint_style "#[fg=colour222]"
# Columns kept free for byobu's own status items other than the window list (logo,
# release, uptime, load, CPU, memory, disk, date and time: about 65 on a stock byobu).
# The window list is measured separately. When the hint would not fit in what is left,
# the *_short text is shown instead, and when even that does not fit, no hint at all
# (a cut-off hint would also hide the window list). Raise this if your status bar shows
# more items (hostname, IP address, ...).
set -g @byobu_hint_reserve 70

# ---- Hint text per situation (highest priority first) ----
# #{s/C-/Ctrl+/:prefix} turns tmux's "C-a" into "Ctrl+a".
# A *_short text is used instead on a narrow terminal (see @byobu_hint_reserve).
# It keeps moving, splitting and closing, and drops the less frequent keys.
# 1. Right after pressing the prefix (Ctrl+a / F12)
set -g @byobu_hint_prefix "[#{s/C-/Ctrl+/:prefix}] %:Split left/right |:Split top/bottom Arrows:Move z:Zoom [:Copy d:Detach"
set -g @byobu_hint_prefix_short "[#{s/C-/Ctrl+/:prefix}] %/|:Split z:Zoom [:Copy d:Detach"
# 2. Copy mode (F7). byobu uses vi keys
set -g @byobu_hint_copy "[Copy mode] Arrows/PgUp:Scroll Space:Select v:Rectangle Enter:Copy /:Search q:Quit (paste: #{s/C-/Ctrl+/:prefix} ])"
set -g @byobu_hint_copy_short "[Copy] Space:Select Enter:Copy /:Search q:Quit"
# 3. Typing into ALL panes (Alt+F9). Easy to trigger by accident, so make it loud.
#    Already short, so it has no *_short text, and it is shown at any width (same for 4).
set -g @byobu_hint_sync "#[fg=colour231,bg=colour160,bold] WARNING: typing goes to ALL panes  Alt+F9:Turn off "
# 4. Zoomed (Shift+F11)
set -g @byobu_hint_zoom "[Zoomed] Shift+F11:Unzoom"
# 5. Several panes in the window
set -g @byobu_hint_panes "Shift+Arrows:Move #{s/C-/Ctrl+/:prefix} then Ctrl+Arrows:Resize Shift+F11:Zoom Ctrl+F6:Close"
set -g @byobu_hint_panes_short "Shift+Arrows:Move Shift+F11:Zoom Ctrl+F6:Close"
# 6. A single pane (default). With one window there is nothing to switch to, so the
#    switch keys give way to F7 (scroll back). _windows is used from two windows up.
set -g @byobu_hint_single "Ctrl+F2:Split left/right Shift+F2:Split top/bottom F2:New window F7:Scroll F8:Rename"
set -g @byobu_hint_single_windows "Ctrl+F2:Split left/right Shift+F2:Split top/bottom F2:New window F3/F4:Switch window F8:Rename"
set -g @byobu_hint_single_short "Ctrl+F2/Shift+F2:Split F2:New window"

# ---- Selection logic ----
# Each text is expanded with #{E:...}, so commas inside a text cannot break the conditional.
# Columns left for the hint: terminal width - @byobu_hint_reserve - window list. The
# window list is measured by expanding window-status-format for every window (plus the
# one-space separator), so many or long-named windows are taken into account.
# Numbers go through #{e|...|:} because plain #{<:...} compares strings ("90" > "140").
# With no client (e.g. `tmux display -p` from a script) there is no width: treat as wide.
set -g @byobu_hint_room "#{?client_width,#{e|-|:#{client_width},#{e|+|:#{@byobu_hint_reserve},#{n:#{W:#{E:window-status-format} }}}},9999}"
# Long text if it fits in @byobu_hint_room (#{n:} = its length), else the short text if
# that fits, else nothing. tmux formats have no functions, hence one line each.
set -g @byobu_hint_pick_prefix "#{?#{e|>=|:#{E:@byobu_hint_room},#{n:#{E:@byobu_hint_prefix}}},#{E:@byobu_hint_prefix},#{?#{e|>=|:#{E:@byobu_hint_room},#{n:#{E:@byobu_hint_prefix_short}}},#{E:@byobu_hint_prefix_short},}}"
set -g @byobu_hint_pick_copy "#{?#{e|>=|:#{E:@byobu_hint_room},#{n:#{E:@byobu_hint_copy}}},#{E:@byobu_hint_copy},#{?#{e|>=|:#{E:@byobu_hint_room},#{n:#{E:@byobu_hint_copy_short}}},#{E:@byobu_hint_copy_short},}}"
set -g @byobu_hint_pick_panes "#{?#{e|>=|:#{E:@byobu_hint_room},#{n:#{E:@byobu_hint_panes}}},#{E:@byobu_hint_panes},#{?#{e|>=|:#{E:@byobu_hint_room},#{n:#{E:@byobu_hint_panes_short}}},#{E:@byobu_hint_panes_short},}}"
set -g @byobu_hint_single_long "#{?#{e|>|:#{session_windows},1},#{E:@byobu_hint_single_windows},#{E:@byobu_hint_single}}"
set -g @byobu_hint_pick_single "#{?#{e|>=|:#{E:@byobu_hint_room},#{n:#{E:@byobu_hint_single_long}}},#{E:@byobu_hint_single_long},#{?#{e|>=|:#{E:@byobu_hint_room},#{n:#{E:@byobu_hint_single_short}}},#{E:@byobu_hint_single_short},}}"
# The text for the current situation (empty if nothing fits). The sync and zoom hints
# skip the width check on purpose.
set -g @byobu_hint_text "#{?client_prefix,#{E:@byobu_hint_pick_prefix},#{?pane_in_mode,#{E:@byobu_hint_pick_copy},#{?synchronize-panes,#{E:@byobu_hint_sync},#{?window_zoomed_flag,#{E:@byobu_hint_zoom},#{?#{>:#{window_panes},1},#{E:@byobu_hint_pick_panes},#{E:@byobu_hint_pick_single}}}}}}"
# Style and trailing space only around a non-empty text, so a hidden hint leaves nothing.
set -g @byobu_hint "#{?#{@byobu_hint_enabled},#{?#{E:@byobu_hint_text},#{E:@byobu_hint_style}#{E:@byobu_hint_text}#[default] ,},}"

# ---- Prepend to byobu's status-right ----
# byobu resets status-right to its default on every F5 before re-reading this file,
# so the hint is prepended exactly once. The check guards against a manual double source.
if-shell -F "#{m:*@byobu_hint*,#{status-right}}" "" "set -gF status-right '##{E:@byobu_hint}#{status-right}'"

# ---- Toggle the hint on/off: prefix + H ----
bind-key H set -gF @byobu_hint_enabled "#{?#{@byobu_hint_enabled},0,1}" \; refresh-client -S
