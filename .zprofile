# Login-shell PATH. Programs started in the background (herdr-core agents, `ssh host cmd`)
# load the login environment and never read .zshrc, so a tool that scripts or hooks need
# on PATH (bun for the Claude Code hooks, for one) must be added here too.
# .zshrc adds the same dirs for interactive shells; typeset -U drops the duplicates.
typeset -U path PATH

[[ -d "$HOME/.local/bin" ]] && path=("$HOME/.local/bin" $path)

if [[ -x /home/linuxbrew/.linuxbrew/bin/brew ]]; then
    eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
fi

[[ -d "$HOME/.atuin/bin" ]] && path=("$HOME/.atuin/bin" $path)

if [[ -d "$HOME/.bun/bin" ]]; then
    export BUN_INSTALL="$HOME/.bun"
    path=("$BUN_INSTALL/bin" $path)
fi

if [[ -x "$HOME/.dotnetup/dotnetup" ]]; then
    eval "$("$HOME/.dotnetup/dotnetup" env script --shell zsh --dotnet --dotnetup)"
fi
