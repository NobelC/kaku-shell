# Utility shell functions

mkcd()   { mkdir -p -- "$1" && cd -- "$1"; }
up()     { local p=; repeat ${1:-1} p+=../; cd "${p:-.}"; }
backup() { cp -a -- "$1" "$1.bak-$(date +%F-%H%M%S)"; }
serve()  { python -m http.server "${1:-8000}"; }
ports()  { ss -tulpn; }
path()   { print -l $path; }
wttr()   { curl -s "wttr.in/${1:-}?format=3"; }
ztime()  { local i; for i in 1 2 3; do ( time zsh -i -c exit ) 2>&1 | grep total; done; }

# Extract archives by format
extract() {
  (( $# )) || { print -u2 "usage: extract <file>..."; return 1; }
  local f
  for f in "$@"; do
    [[ -f $f ]] || { print -u2 "extract: file not found: $f"; continue; }
    if (( $+commands[ouch] )); then ouch decompress "$f"; continue; fi
    case ${f:l} in
      *.tar.gz|*.tgz)   tar xzf "$f" ;;
      *.tar.bz2|*.tbz2) tar xjf "$f" ;;
      *.tar.xz|*.txz)   tar xJf "$f" ;;
      *.tar.zst)        tar --zstd -xf "$f" ;;
      *.tar)            tar xf "$f" ;;
      *.zip)            unzip "$f" ;;
      *.7z)             7z x "$f" ;;
      *.rar)            unrar x "$f" ;;
      *.gz)             gunzip -k "$f" ;;
      *.bz2)            bunzip2 -k "$f" ;;
      *.xz)             unxz -k "$f" ;;
      *.zst)            unzstd "$f" ;;
      *) print -u2 "extract: unsupported format: $f" ;;
    esac
  done
}

# Yazi wrapper that updates shell working directory on exit
if (( $+commands[yazi] )); then
  y() {
    local tmp cwd
    tmp="$(mktemp -t yazi-cwd.XXXXXX)"
    command yazi "$@" --cwd-file="$tmp"
    IFS= read -r -d '' cwd < "$tmp"
    [[ -n $cwd && $cwd != $PWD && -d $cwd ]] && builtin cd -- "$cwd"
    rm -f -- "$tmp"
  }
  alias yazi='y'
fi

# Print active ANSI palette (follows Matugen theme)
colors() {
  local i
  for i in {0..15}; do
    printf '\e[48;5;%sm %3s \e[0m' $i $i
    (( i == 7 || i == 15 )) && printf '\n'
  done
}

if (( $+commands[fzf] )); then
  _fd_dirs() { if (( $+commands[fd] )); then fd --type d --hidden --exclude .git "$@"; else find "${1:-.}" -type d -not -path '*/.git/*'; fi }
  _fd_files() { if (( $+commands[fd] )); then fd --type f --hidden --exclude .git "$@"; else find "${1:-.}" -type f -not -path '*/.git/*'; fi }

  # Fuzzy directory jump
  fcd() {
    local d
    d=$(_fd_dirs ${1:-.} | fzf --prompt='cd ❯ ' --preview 'eza --tree --level=2 --icons=auto --color=always {} 2>/dev/null') && cd -- "$d"
  }

  # Fuzzy file edit
  fe() {
    local prev='head -n 200 {}'; local -a f
    (( $+commands[bat] )) && prev='bat --color=always --style=numbers --line-range=:200 {}'
    f=("${(@f)$(_fd_files ${1:-.} | fzf -m --prompt='edit ❯ ' --preview "$prev")}")
    [[ -n $f[1] ]] && ${EDITOR:-nvim} "${f[@]}"
  }

  # Search with ripgrep and open match in $EDITOR
  if (( $+commands[rg] )); then
    rgf() {
      rg --line-number --no-heading --color=always --smart-case "$@" \
        | fzf --ansi --delimiter : --prompt='rg ❯ ' \
              --preview 'bat --color=always --highlight-line {2} {1}' \
              --preview-window='right,60%,+{2}+3/3' \
              --bind 'enter:become(${EDITOR:-nvim} {1} +{2})'
    }
  fi

  # Interactive process kill
  fkill() {
    local pids
    pids=$(ps -u "$USER" -o pid=,comm=,args= | fzf -m --prompt='kill ❯ ' | awk '{print $1}') || return
    [[ -n $pids ]] && print -l $pids | xargs kill -"${1:-15}"
  }
fi

# Interactive package install and removal
pacs() {
  local helper='sudo pacman'; (( $+commands[paru] )) && helper='paru'
  local -a sel
  sel=("${(@f)$( { (( $+commands[paru] )) && paru -Slq || pacman -Slq; } 2>/dev/null | sort -u \
      | fzf -m --prompt='install ❯ ' --preview 'pacman -Si {1} 2>/dev/null || paru -Si {1} 2>/dev/null')}")
  [[ -n $sel[1] ]] && ${=helper} -S --needed "${sel[@]}"
}

pacr() {
  pacman -Qq | fzf -m --prompt='remove ❯ ' --preview 'pacman -Qi {1}' | xargs -ro sudo pacman -Rns
}

# Print [[note]] wikilink map in ~/Notes
notemap() {
  local root="${1:-$HOME/Notes}"
  [[ -d "$root" ]] || { print -u2 "notemap: directory not found: $root"; return 1; }
  while IFS= read -r -d '' f; do
    local rel="${f#$root/}"
    local refs
    refs=$(grep -oE '\[\[[^]]+\]\]' "$f" 2>/dev/null | tr '\n' ' ' | sed 's/ *$//')
    if [[ -n "$refs" ]]; then
      printf '%s -> %s\n' "$rel" "$refs"
    else
      printf '%s\n' "$rel"
    fi
  done < <(find "$root" -type f -name '*.md' -not -path '*/.obsidian/*' -print0 | sort -z)
}
