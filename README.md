# dotfiles-dev

Personal dotfiles for my development environment on **Linux only (Debian/Ubuntu with apt)**, including VS Code DevContainers. `install.sh` exits right away on macOS or anything without `apt-get`.

## What's included

**Shell (Zsh):**
- **Oh My Posh** prompt with environment-aware colors (green for VS Code dev containers, orange for Codespaces, purple for hosts whose name contains `-dev`)
- **zsh-autosuggestions** - fish-like history suggestions (Right Arrow to accept)
- **zsh-syntax-highlighting** - colors commands as you type

**Tools:**
- **Atuin** - visual history search (Up arrow to browse, Ctrl+R to search)
- **bat** - `cat` with syntax highlighting (`cat` is aliased to it in plain style; `bat FILE` adds line numbers and a header). Highlights `.env` files out of the box
- **fzf** - fuzzy finder (Ctrl+T for files, Alt+C for cd, `**` completion)
- **tmux** - terminal multiplexer with mouse support and 256-color
- **Zoxide** - smart `cd` replacement (`cd` jumps to frequent directories, `cdi` to pick interactively)
- **lazydocker** - terminal UI for Docker (optional)
- **lazygit** - terminal UI for Git (optional)
- **gh** - GitHub CLI (optional)
- **Homebrew** - package manager, used for zoxide, lazydocker, lazygit, gh and navi when present (optional; skipped when running as root, since Homebrew refuses to run as root)
- **navi** - interactive cheatsheets (Ctrl+G to search and insert a command) (optional), with personal sheets for docker, git, ssh and debian in `cheats/`

**Editor:**
- Minimal Vim config with search highlighting and smart indent. The system clipboard is used only when Vim is built with `+clipboard` (e.g. `vim-gtk3`; plain `vim` on headless hosts skips it)
- nano syntax highlighting for `.env` files (keys, values, quoted strings, `${VAR}` references, comments); add more syntaxes as `nano/*.nanorc`

## Install

One-liner:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/marcfabregatb/dotfiles-dev/main/install.sh)
```

Or manually:

```bash
git clone https://github.com/marcfabregatb/dotfiles-dev.git ~/dotfiles-dev
cd ~/dotfiles-dev && ./install.sh
```

### VS Code DevContainers

Add to your VS Code **settings.json**:

```json
"dotfiles.repository": "https://github.com/marcfabregatb/dotfiles-dev.git",
"dotfiles.targetPath": "~/dotfiles-dev",
"dotfiles.installCommand": "bash ./install.sh"
```

## Local overrides

Machine-specific or private shell config (tool installers that append to `.zshrc`, secrets, host-only aliases) goes in `~/.zshrc.local`. It is not tracked, and `.zshrc` sources it if present, before the plugins so syntax highlighting stays last.

## Nerd Fonts

The prompt icons are drawn by the terminal on your **client machine** (the laptop or desktop you connect from), not by the Linux host or devcontainer. Install a [Nerd Font](https://www.nerdfonts.com/) there:

```bash
oh-my-posh font install CascadiaCode
```

`install.sh` runs this itself only when it finds a desktop session (`$DISPLAY` or `$WAYLAND_DISPLAY`), and a font failure never fails the install.

Then in VS Code settings:

```json
"terminal.integrated.fontFamily": "'CaskaydiaCove Nerd Font'"
```

## Files

| File | Purpose |
|---|---|
| `install.sh` | Idempotent installer (only installs what's missing; works as root without sudo; backs up existing dotfiles to `*.bak.<timestamp>`; lists failed steps and exits non-zero) |
| `.zshrc` | Zsh config: plugins, tools, completion, history; sources untracked `~/.zshrc.local` |
| `.vimrc` | Vim settings |
| `.tmux.conf` | tmux settings |
| `.nanorc` | nano settings; loads the syntaxes in `nano/` |
| `nano/` | Extra nano syntax files, linked into `~/.nano/` |
| `theme.omp.json` | Oh My Posh prompt theme |
| `cheats/` | navi cheatsheets for docker, git, ssh and debian |
| `plugins/` | Zsh plugins, cloned by `install.sh` (not tracked in git) |
