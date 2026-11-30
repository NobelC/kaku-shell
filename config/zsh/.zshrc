# Modular Zsh configuration (managed via GNU Stow)
# Machine-local overrides (untracked): ~/.config/zsh/local.zsh
# Startup profiling: ZSH_PROF=1 zsh -i -c exit

[[ -n $ZSH_PROF ]] && zmodload zsh/zprof

ZSHCONF="${XDG_CONFIG_HOME:-$HOME/.config}/zsh"

for _f in "$ZSHCONF"/conf.d/*.zsh(N); do
  source "$_f"
done
unset _f

[[ -r $ZSHCONF/local.zsh ]] && source "$ZSHCONF/local.zsh"

[[ -n $ZSH_PROF ]] && zprof
true

# Local machine-only overrides (not tracked in git)
[[ -r "$HOME/.zshrc.local" ]] && source "$HOME/.zshrc.local"
