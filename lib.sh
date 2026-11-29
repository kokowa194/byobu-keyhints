# shellcheck shell=bash
# Shared by install.sh and uninstall.sh (sourced, not run).

# Same lookup order as byobu: ~/.byobu if it exists, otherwise the XDG location.
config_dir() {
  if [ -n "${BYOBU_CONFIG_DIR:-}" ]; then echo "$BYOBU_CONFIG_DIR"
  elif [ -d "$HOME/.byobu" ]; then echo "$HOME/.byobu"
  else echo "${XDG_CONFIG_HOME:-$HOME/.config}/byobu"
  fi
}

# The windows.tmux line that install.sh --with-layout wrote up to v0.2.0 (the option is
# gone now). Kept only so uninstall.sh can still remove it from older installs. A
# windows.tmux cannot hold a marker comment (byobu splits it on whitespace into tmux's
# command line), so the file is recognised by this exact content instead.
legacy_layout_line() {
  local c="-c $HOME"
  echo "new-session $c ; split-window -h $c ; split-window -v $c ; select-pane -t 0 ; split-window -v $c ; select-pane -t 0"
}
