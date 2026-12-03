# Modular neo-brutalist prompt (ANSI palette, single git status call, no PROMPT_SUBST)
# Optional overrides in ~/.config/zsh/local.zsh:
#   PROMPT_GIT=0, PROMPT_SPACING=0, PROMPT_DURATION_MIN=3, PROMPT_C_USER/ACCENT_SOFT/TEXT/SEP/SURFACE

autoload -Uz add-zsh-hook
zmodload zsh/datetime 2>/dev/null

: ${PROMPT_GIT:=1}
: ${PROMPT_SPACING:=1}
: ${PROMPT_DURATION_MIN:=3}
: ${PROMPT_C_USER:=4}
: ${PROMPT_C_ACCENT_SOFT:=5}
: ${PROMPT_C_TEXT:=15}
: ${PROMPT_C_SEP:=8}
: ${PROMPT_C_SURFACE:=0}

typeset -g _p_rc=0 _p_start= _p_seen= _p_git= _p_dur=

# Capture exit code first before other precmd hooks run
_prompt_capture() { _p_rc=$?; }
_prompt_preexec() { _p_start=$EPOCHREALTIME; }

# Escape % in dynamic text so it is never expanded as prompt escapes
_p_esc() { REPLY=${1//\%/%%}; }

_prompt_git() {
  _p_git=
  [[ $PROMPT_GIT == 1 ]] || return
  local out
  out=$(command git --no-optional-locks status --porcelain=v2 --branch 2>/dev/null) || return

  local line oid= branch= ab
  local -i ahead=0 behind=0 staged=0 changed=0 untracked=0 conflicts=0
  for line in "${(@f)out}"; do
    case $line in
      '# branch.oid '*)  oid=${line#'# branch.oid '} ;;
      '# branch.head '*) branch=${line#'# branch.head '} ;;
      '# branch.ab '*)   ab=(${=${line#'# branch.ab '}}); ahead=${ab[1]#+}; behind=${ab[2]#-} ;;
      '1 '*|'2 '*)       [[ ${line[3]} != . ]] && (( staged++ )); [[ ${line[4]} != . ]] && (( changed++ )) ;;
      'u '*)             (( conflicts++ )) ;;
      '? '*)             (( untracked++ )) ;;
    esac
  done
  [[ $branch == '(detached)' ]] && branch="${oid[1,7]}"
  _p_esc "$branch"; branch=$REPLY

  local stats=
  (( ahead ))     && stats+=" %F{$PROMPT_C_ACCENT_SOFT}⇡${ahead}%f"
  (( behind ))    && stats+=" %F{1}⇣${behind}%f"
  (( conflicts )) && stats+=" %K{1}%F{$PROMPT_C_TEXT}%B !${conflicts} %b%f%k"
  (( staged ))    && stats+=" %F{$PROMPT_C_ACCENT_SOFT}+${staged}%f"
  (( changed ))   && stats+=" %F{$PROMPT_C_USER}!${changed}%f"
  (( untracked )) && stats+=" %F{$PROMPT_C_SEP}?${untracked}%f"
  (( !conflicts && !staged && !changed && !untracked )) && stats+=" %F{$PROMPT_C_ACCENT_SOFT}OK%f"

  _p_git=" %F{$PROMPT_C_ACCENT_SOFT}[%f %F{$PROMPT_C_SEP}GIT //%f %F{$PROMPT_C_USER}%B"$'\ue0a0'"%b%f %F{$PROMPT_C_TEXT}%B${branch}%b%f${stats} %F{$PROMPT_C_ACCENT_SOFT}]%f"
}

_prompt_precmd() {
  # Elapsed time for previous command
  _p_dur=
  if [[ -n $_p_start ]]; then
    local -F d=$(( EPOCHREALTIME - _p_start )); _p_start=
    if (( d >= PROMPT_DURATION_MIN )); then
      local -i s=$d
      if   (( s >= 3600 )); then _p_dur="$(( s/3600 ))h$(( s%3600/60 ))m"
      elif (( s >= 60 ));   then _p_dur="$(( s/60 ))m$(( s%60 ))s"
      else                       _p_dur="${s}s"
      fi
    fi
  fi

  _prompt_git

  # Modular blocks for directory, git, and optional runtime context
  local dir_mod="%F{$PROMPT_C_ACCENT_SOFT}[%f %F{$PROMPT_C_SEP}DIR //%f %B%F{$PROMPT_C_TEXT}%(5~|%-1~/…/%3~|%~)%f%b %F{$PROMPT_C_ACCENT_SOFT}]%f"

  local extra=
  local venv=${VIRTUAL_ENV:t}; [[ -z $venv ]] && venv=$CONDA_DEFAULT_ENV
  if [[ -n $venv ]]; then
    _p_esc "$venv"
    extra+=" %F{$PROMPT_C_ACCENT_SOFT}[%f %F{$PROMPT_C_SEP}ENV //%f %F{$PROMPT_C_TEXT}${REPLY}%f %F{$PROMPT_C_ACCENT_SOFT}]%f"
  fi
  [[ -n $SSH_CONNECTION ]] && extra+=" %K{1}%F{$PROMPT_C_TEXT}%B SSH %b%f%k"

  local user_badge arrow
  if (( _p_rc == 0 )); then
    arrow="%F{$PROMPT_C_USER}"
  else
    arrow="%F{1}"
  fi
  user_badge="%K{$PROMPT_C_SURFACE}%F{$PROMPT_C_ACCENT_SOFT}%B SHL-01 %b%f%k%(!.%K{1}.%K{$PROMPT_C_USER})%F{$PROMPT_C_TEXT}%B %n@%m %b%f%k"

  PROMPT="%F{$PROMPT_C_ACCENT_SOFT}┏━%f ${user_badge} ${dir_mod}${_p_git}${extra}"$'\n'"%F{$PROMPT_C_ACCENT_SOFT}┗━━%f ${arrow}%B%(!.#.▶)%b%f "

  # Right prompt: modular exit code, command duration, background jobs, and clock
  local r=
  (( _p_rc != 0 )) && r+="%K{1}%F{$PROMPT_C_TEXT}%B ERR ${_p_rc} %b%f%k "
  [[ -n $_p_dur ]] && r+="%F{$PROMPT_C_ACCENT_SOFT}[%f %F{$PROMPT_C_SEP}EXEC //%f %F{$PROMPT_C_TEXT}${_p_dur}%f %F{$PROMPT_C_ACCENT_SOFT}]%f "
  r+="%(1j.%F{$PROMPT_C_ACCENT_SOFT}[%f %F{$PROMPT_C_SEP}BG //%f %F{$PROMPT_C_TEXT}%j%f %F{$PROMPT_C_ACCENT_SOFT}]%f .)"
  RPROMPT=$r

  [[ $PROMPT_SPACING == 1 && -n $_p_seen ]] && print
  _p_seen=1
}

PROMPT2="%F{$PROMPT_C_ACCENT_SOFT}┃   %f"
ZLE_RPROMPT_INDENT=0
setopt TRANSIENT_RPROMPT

add-zsh-hook preexec _prompt_preexec
add-zsh-hook precmd  _prompt_precmd
precmd_functions=(_prompt_capture ${precmd_functions:#_prompt_capture})
