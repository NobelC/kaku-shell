# Keybindings (emacs mode)
bindkey -e

# Home, End, and Delete sequences
bindkey '^[[H'  beginning-of-line;  bindkey '^[[1~' beginning-of-line;  bindkey '^[OH' beginning-of-line
bindkey '^[[F'  end-of-line;        bindkey '^[[4~' end-of-line;        bindkey '^[OF' end-of-line
bindkey '^[[3~' delete-char

# Word navigation and deletion
bindkey '^[[1;5C' forward-word
bindkey '^[[1;5D' backward-word
bindkey '^H'      backward-kill-word
bindkey '^[[3;5~' kill-word

# Reverse menu completion with Shift+Tab
bindkey '^[[Z' reverse-menu-complete
bindkey -M menuselect '^[[Z' reverse-menu-complete

# Filtered history search with Up/Down
if (( $+widgets[history-substring-search-up] )); then
  bindkey '^[[A' history-substring-search-up;   bindkey '^[OA' history-substring-search-up
  bindkey '^[[B' history-substring-search-down; bindkey '^[OB' history-substring-search-down
else
  autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
  zle -N up-line-or-beginning-search; zle -N down-line-or-beginning-search
  bindkey '^[[A' up-line-or-beginning-search;   bindkey '^[OA' up-line-or-beginning-search
  bindkey '^[[B' down-line-or-beginning-search; bindkey '^[OB' down-line-or-beginning-search
fi

# Accept autosuggestion with Ctrl+Space
(( $+widgets[autosuggest-accept] )) && bindkey '^ ' autosuggest-accept

# Edit command line in $EDITOR with Ctrl+X Ctrl+E
autoload -Uz edit-command-line
zle -N edit-command-line
bindkey '^X^E' edit-command-line

# Toggle sudo prefix with Esc Esc
_sudo_toggle() {
  [[ -z $BUFFER ]] && BUFFER=$history[$((HISTCMD-1))]
  if [[ $BUFFER == sudo\ * ]]; then BUFFER="${BUFFER#sudo }"; else BUFFER="sudo $BUFFER"; fi
  CURSOR=${#BUFFER}
}
zle -N _sudo_toggle
bindkey '\e\e' _sudo_toggle

# Resume background job or stash current input with Ctrl+Z
_fg_toggle() {
  if (( ${#BUFFER} == 0 )); then BUFFER=fg; zle accept-line
  else zle push-input; zle clear-screen; fi
}
zle -N _fg_toggle
bindkey '^Z' _fg_toggle
