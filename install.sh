#!/bin/bash
# A pipeline fails if any part fails, so "curl ... | bash" notices a failed download
set -o pipefail

# Debian/Ubuntu only: fail now instead of half-installing on macOS or Alpine
if [ "$(uname -s)" != "Linux" ] || ! command -v apt-get &> /dev/null; then
    echo "This installer supports Linux with apt (Debian/Ubuntu) only." >&2
    exit 1
fi

REPO_URL="https://github.com/marcfabregatb/dotfiles-dev.git"
TARGET_DIR="$HOME/dotfiles-dev"

# Run privileged commands directly when already root (e.g. devcontainers without sudo)
SUDO=""
[ "$(id -u)" -ne 0 ] && SUDO="sudo"

# Keep apt from blocking on debconf prompts (tzdata etc.). sudo resets the environment,
# so apt_get passes the variable through explicitly
export DEBIAN_FRONTEND=noninteractive
apt_get() { $SUDO env DEBIAN_FRONTEND=noninteractive apt-get "$@"; }

# Bootstrap: with no script on disk (bash <(curl ...), the form the README documents),
# clone the repo first. "curl | bash" also lands here, but it eats stdin, so the optional
# tool prompts are skipped; use the process-substitution form to get them.
if [ -z "${BASH_SOURCE[0]}" ] || [ "${BASH_SOURCE[0]}" = "bash" ] || [[ "${BASH_SOURCE[0]}" == /dev/* ]] || [[ "${BASH_SOURCE[0]}" == /proc/* ]]; then
    echo "Cloning dotfiles-dev..."
    if ! command -v git &> /dev/null; then
        { apt_get update && apt_get install -y git; } || { echo "Could not install git." >&2; exit 1; }
    fi
    if [ -d "$TARGET_DIR/.git" ]; then
        git -C "$TARGET_DIR" pull --ff-only || sync_failed=1
    else
        git clone "$REPO_URL" "$TARGET_DIR" || sync_failed=1
    fi
    if [ -n "${sync_failed:-}" ] || [ ! -d "$TARGET_DIR/.git" ]; then
        echo "Could not clone or update $TARGET_DIR (uncommitted changes there?)." >&2
        exit 1
    fi
    exec bash "$TARGET_DIR/install.sh" "$@"
fi

DOTFILES_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# Steps that failed; reported at the end instead of aborting the whole install
failed=()

echo "Starting dotfiles-dev installation..."

# -- Make previously installed tools visible (this runs in bash, not zsh) --
load_brew_env() {
    if [ -f "/home/linuxbrew/.linuxbrew/bin/brew" ]; then
        eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
    fi
}

export PATH="$HOME/.local/bin:$HOME/.atuin/bin:$PATH"
load_brew_env

# -- Clean up stale plugins from previous installs --
ACTIVE_PLUGINS=("zsh-autosuggestions" "zsh-syntax-highlighting")

if [ -d "$DOTFILES_DIR/plugins" ]; then
    for dir in "$DOTFILES_DIR/plugins"/*/; do
        [ ! -d "$dir" ] && continue
        plugin_name=$(basename "$dir")
        found=false
        for active in "${ACTIVE_PLUGINS[@]}"; do
            [ "$plugin_name" = "$active" ] && found=true
        done
        if [ "$found" = false ]; then
            echo "Removing old plugin: $plugin_name"
            rm -rf "$dir"
        fi
    done
fi

rm -f "$HOME"/.zcompdump*
mkdir -p "$DOTFILES_DIR/plugins"

# -- Install apt packages (only missing ones) --
apt_packages=(vim nano zsh curl git fzf unzip tmux rsync bat)
missing=()
for pkg in "${apt_packages[@]}"; do
    if command -v "$pkg" &> /dev/null; then
        # Minimal images ship vim-tiny, which provides `vim` but lacks syntax support;
        # captured first because grep -q can cut vim off and fail under pipefail
        if [ "$pkg" = "vim" ]; then
            vim_info=$(vim --version 2>/dev/null)
            grep -q '+syntax' <<< "$vim_info" || missing+=("$pkg")
        fi
        continue
    fi
    # Debian/Ubuntu install bat's command as batcat
    [ "$pkg" = "bat" ] && command -v batcat &> /dev/null && continue
    missing+=("$pkg")
done

if [ ${#missing[@]} -gt 0 ]; then
    echo "Installing missing packages: ${missing[*]}..."
    { apt_get update && apt_get install -y "${missing[@]}"; } || failed+=("apt packages (${missing[*]})")
fi

# -- Symlink config files (before tool installs so ~/.zshrc exists) --
# A real file already in place is kept as <file>.bak.<timestamp> instead of being overwritten
link_file() {
    local src=$1 dest=$2
    mkdir -p "$(dirname "$dest")"
    if [ -e "$dest" ] && [ ! -L "$dest" ]; then
        local backup
        backup="$dest.bak.$(date +%Y%m%d%H%M%S)"
        echo "Backing up existing $dest to $backup"
        mv "$dest" "$backup"
    fi
    ln -sf "$src" "$dest"
}

echo "Creating symlinks..."
link_file "$DOTFILES_DIR/.zshrc" "$HOME/.zshrc"
link_file "$DOTFILES_DIR/.vimrc" "$HOME/.vimrc"
link_file "$DOTFILES_DIR/.tmux.conf" "$HOME/.tmux.conf"
link_file "$DOTFILES_DIR/.nanorc" "$HOME/.nanorc"
mkdir -p "$HOME/.nano"
for syntax in "$DOTFILES_DIR"/nano/*.nanorc; do
    # An empty nano/ leaves the glob unexpanded; don't link a literal "*.nanorc"
    [ -e "$syntax" ] || continue
    link_file "$syntax" "$HOME/.nano/$(basename "$syntax")"
done

# -- Clone zsh plugins --
install_plugin() {
    local name=$1 url=$2
    local target="$DOTFILES_DIR/plugins/$name"
    if [ ! -d "$target" ] || [ -z "$(ls -A "$target" 2>/dev/null)" ]; then
        rm -rf "$target"
        echo "Downloading $name..."
        git clone --depth 1 "$url" "$target" || failed+=("$name")
    fi
}

install_plugin "zsh-autosuggestions" "https://github.com/zsh-users/zsh-autosuggestions"
install_plugin "zsh-syntax-highlighting" "https://github.com/zsh-users/zsh-syntax-highlighting"

# -- Optional tools (interactive prompt) --
ask_install() {
    local name=$1
    # Skip prompt if already installed
    command -v "$name" &> /dev/null && return 1
    # Skip prompts in non-interactive mode (e.g. piped scripts in CI)
    [[ ! -t 0 ]] && return 1
    read -rp "Install $name? [y/N] " answer
    [[ "$answer" =~ ^[Yy]$ ]]
}

# Homebrew goes first so the tools below can use it. Its installer refuses to run as root.
if [ "$(id -u)" -ne 0 ] && ask_install "brew"; then
    echo "Installing Homebrew..."
    # Minimal images lack the build tools Homebrew needs
    if ! { apt_get update && apt_get install -y build-essential procps file; }; then
        failed+=("Homebrew prerequisites")
    # Download first: bash -c "" on a failed download would succeed silently
    elif brew_installer=$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh); then
        /bin/bash -c "$brew_installer" || failed+=("Homebrew")
    else
        failed+=("Homebrew (download)")
    fi
fi

# Configure brew PATH for current session if it was just installed
load_brew_env

# -- Install Oh My Posh (direct binary into ~/.local/bin, no sudo or Homebrew needed) --
if ! command -v oh-my-posh &> /dev/null; then
    echo "Installing Oh My Posh..."
    mkdir -p "$HOME/.local/bin"
    if curl -fsSL https://ohmyposh.dev/install.sh | bash -s -- -d "$HOME/.local/bin"; then
        # Fonts render on the client terminal, so only install one when a desktop session
        # exists here. A font failure never fails the install.
        # Nerd Fonts name for Cascadia Code; it installs as "CaskaydiaCove Nerd Font"
        if [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then
            oh-my-posh font install CascadiaCode || echo "Warning: Nerd Font install failed; install one on your client machine." >&2
        fi
    else
        failed+=("oh-my-posh")
    fi
fi

# -- Install Zoxide (official installer; apt's version is too old for --cmd cd) --
# Captured first rather than piped into grep -q, which can cut zoxide off and fail under pipefail
if ! grep -q __zoxide_cd <<< "$(zoxide init zsh --cmd cd 2>/dev/null)"; then
    echo "Installing Zoxide..."
    if command -v brew &> /dev/null; then
        brew install zoxide || failed+=("zoxide")
    else
        curl -sSfL https://raw.githubusercontent.com/ajeetdsouza/zoxide/main/install.sh | sh || failed+=("zoxide")
    fi
fi

# -- Install Atuin (visual shell history with Up arrow navigation) --
# Its installer appends a hook to ~/.zshrc (a symlink into this repo) unless the file
# already contains `atuin init zsh`, so keep that text in .zshrc. ~/.atuin/bin is on PATH above.
if ! command -v atuin &> /dev/null; then
    echo "Installing Atuin..."
    curl --proto '=https' --tlsv1.2 -LsSf https://setup.atuin.sh | sh || failed+=("atuin")
fi

# Install a jesseduffield release binary (lazygit, lazydocker) into /usr/local/bin.
# Returns 0 on success or unsupported architecture (skipped), 1 on a real failure.
install_github_tarball() {
    local name=$1 repo=$2 arch tag_url version tmp rc=1
    case "$(uname -m)" in
        x86_64) arch="x86_64" ;;
        aarch64|arm64) arch="arm64" ;;
        *) echo "Skipping $name: unsupported architecture $(uname -m)"; return 0 ;;
    esac
    # Read the version from the releases/latest redirect (.../tag/vX.Y.Z); unlike the
    # GitHub API this has no 60-requests-per-hour limit
    tag_url=$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$repo/releases/latest") || return 1
    version=${tag_url##*/v}
    [[ "$version" =~ ^[0-9][0-9.]*$ ]] || return 1
    # Download in a temp dir, never the current directory (which may be this repo)
    tmp=$(mktemp -d) || return 1
    if curl -fsSLo "$tmp/$name.tar.gz" "https://github.com/$repo/releases/download/v${version}/${name}_${version}_Linux_${arch}.tar.gz" \
        && $SUDO tar xf "$tmp/$name.tar.gz" -C /usr/local/bin "$name"; then
        rc=0
    fi
    rm -rf "$tmp"
    return $rc
}

if ask_install "lazydocker"; then
    echo "Installing lazydocker..."
    if command -v brew &> /dev/null; then
        brew install lazydocker || failed+=("lazydocker")
    else
        install_github_tarball lazydocker jesseduffield/lazydocker || failed+=("lazydocker")
    fi
fi

if ask_install "lazygit"; then
    echo "Installing lazygit..."
    if command -v brew &> /dev/null; then
        brew install lazygit || failed+=("lazygit")
    else
        install_github_tarball lazygit jesseduffield/lazygit || failed+=("lazygit")
    fi
fi

if ask_install "gh"; then
    echo "Installing GitHub CLI..."
    if command -v brew &> /dev/null; then
        brew install gh || failed+=("gh")
    else
        {
            $SUDO mkdir -p -m 755 /etc/apt/keyrings \
            && curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | $SUDO tee /etc/apt/keyrings/githubcli-archive-keyring.gpg > /dev/null \
            && $SUDO chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg \
            && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | $SUDO tee /etc/apt/sources.list.d/github-cli.list > /dev/null \
            && apt_get update && apt_get install -y gh
        } || failed+=("gh")
    fi
fi

if ask_install "navi"; then
    echo "Installing navi..."
    if command -v brew &> /dev/null; then
        brew install navi || failed+=("navi")
    elif navi_installer=$(curl -fsSL https://raw.githubusercontent.com/denisidoro/navi/master/scripts/install); then
        BIN_DIR="$HOME/.local/bin" bash -c "$navi_installer" || failed+=("navi")
    else
        failed+=("navi (download)")
    fi
fi

# -- Set zsh as default shell --
# Compare the login shell in the passwd database ($SHELL is just the inherited env var),
# with both paths resolved so /bin/zsh and /usr/bin/zsh count as the same
zsh_path=$(command -v zsh)
if [ -z "$zsh_path" ]; then
    echo "Skipping default shell change: zsh is not installed."
else
    zsh_path=$(readlink -f "$zsh_path")
    login_shell=$(getent passwd "$(whoami)" | cut -d: -f7)
    if [ "$(readlink -f "$login_shell" 2>/dev/null)" != "$zsh_path" ]; then
        echo "Setting zsh as default shell..."
        $SUDO chsh -s "$zsh_path" "$(whoami)" || failed+=("set zsh as default shell")
    fi
fi

if [ ${#failed[@]} -gt 0 ]; then
    echo >&2
    echo "Finished with errors. These steps failed:" >&2
    printf '  - %s\n' "${failed[@]}" >&2
    echo "Fix the cause (often network) and re-run ./install.sh; it only retries what is missing." >&2
    exit 1
fi

echo "Done! Restart your terminal or run: source ~/.zshrc"
