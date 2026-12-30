#!/usr/bin/env bash
#
# Install Spotify and Spicetify on Arch Linux.
#
# Spotify comes from Arch's official spotify-launcher package (or an existing
# /opt/spotify installation). Spicetify is downloaded from its official GitHub
# releases, configured, and applied. Spicetify Marketplace is installed unless
# --no-marketplace is passed.

set -Eeuo pipefail

readonly ARCH_RELEASE_FILE="/etc/arch-release"
readonly SPICETIFY_DIR="$HOME/.spicetify"
readonly CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
readonly DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
readonly SPOTIFY_PREFS_PATH="$CONFIG_HOME/spotify/prefs"
readonly LAUNCHER_SPOTIFY_PATH="$DATA_HOME/spotify-launcher/install/usr/share/spotify"
readonly SPICETIFY_LATEST_URL="https://github.com/spicetify/cli/releases/latest"
readonly SPICETIFY_DOWNLOAD_BASE="https://github.com/spicetify/cli/releases/download"
readonly MARKETPLACE_INSTALL_URL="https://raw.githubusercontent.com/spicetify/marketplace/main/resources/install.sh"
readonly RC_MARKER="# Added by spotify-arch-installer"

SUDO=()
TMP_DIR=""
SPOTIFY_PATH=""
SPOTIFY_SOURCE=""
SPICETIFY_VERSION=""
INSTALL_MARKETPLACE=true

info() {
    printf '==> %s\n' "$*"
}

warn() {
    printf 'warning: %s\n' "$*" >&2
}

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

cleanup() {
    if [[ -n "${TMP_DIR:-}" && -d "$TMP_DIR" ]]; then
        rm -rf -- "$TMP_DIR"
    fi
}

usage() {
    cat <<'EOF'
Usage: ./install.sh [OPTION]

Install Spotify on Arch Linux, then download, configure, and apply Spicetify.

Options:
  --no-marketplace  Do not install Spicetify Marketplace
  -h, --help        Show this help

The installer uses spotify-launcher from Arch's extra repository. If Spotify is
already installed in /opt/spotify, it uses that installation instead.
EOF
}

parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --no-marketplace)
                INSTALL_MARKETPLACE=false
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                printf 'error: unknown option: %s\n\n' "$1" >&2
                usage >&2
                exit 2
                ;;
        esac
        shift
    done
}

require_supported_system() {
    [[ -f "$ARCH_RELEASE_FILE" ]] || die "This installer supports Arch Linux only ($ARCH_RELEASE_FILE is missing)."
    command -v pacman >/dev/null 2>&1 || die "pacman was not found. This installer supports Arch Linux only."
    [[ "$(uname -m)" == "x86_64" ]] || die "Spotify for Linux and Spicetify's Linux builds require an x86_64 system."

    if [[ "${EUID}" -eq 0 ]]; then
        die "Run this installer as a normal user. Do not run it as root or with sudo."
    fi
}

setup_privileges() {
    if command -v sudo >/dev/null 2>&1; then
        SUDO=(sudo)
        info "Checking administrator access (sudo may ask for your password)..."
        sudo -v || die "Administrator access is required to install packages."
    elif command -v doas >/dev/null 2>&1; then
        SUDO=(doas)
    else
        die "Install sudo or doas, then run this installer again."
    fi
}

detect_existing_spotify() {
    if [[ -x /opt/spotify/spotify && -d /opt/spotify/Apps ]]; then
        SPOTIFY_PATH="/opt/spotify"
        SPOTIFY_SOURCE="opt"
        info "Found an existing Spotify installation at /opt/spotify."
    fi
}

install_packages() {
    local packages=(curl)

    if [[ -z "$SPOTIFY_PATH" ]]; then
        SPOTIFY_SOURCE="launcher"
        packages+=(spotify-launcher)
    fi

    if [[ "$INSTALL_MARKETPLACE" == true ]]; then
        packages+=(unzip)
    fi

    info "Installing packages: ${packages[*]}"
    "${SUDO[@]}" pacman -S --needed --noconfirm "${packages[@]}" \
        || die "pacman could not install the required packages. Update your system with 'sudo pacman -Syu' and try again."

    command -v curl >/dev/null 2>&1 || die "curl is still missing after package installation."
    if [[ "$INSTALL_MARKETPLACE" == true ]]; then
        command -v unzip >/dev/null 2>&1 || die "unzip is still missing after package installation."
    fi
}

install_spotify_files() {
    if [[ "$SPOTIFY_SOURCE" == "launcher" ]]; then
        if [[ ! -x "$LAUNCHER_SPOTIFY_PATH/spotify" || ! -d "$LAUNCHER_SPOTIFY_PATH/Apps" ]]; then
            info "Downloading the official Spotify client with spotify-launcher..."
            spotify-launcher --force-update --no-exec \
                || warn "spotify-launcher reported an error. Checking the downloaded files..."
        else
            info "Spotify files from spotify-launcher are already present."
        fi

        SPOTIFY_PATH="$LAUNCHER_SPOTIFY_PATH"
        [[ -x "$SPOTIFY_PATH/spotify" && -d "$SPOTIFY_PATH/Apps" ]] \
            || die "Spotify download failed: $SPOTIFY_PATH is incomplete. Check your network connection and run the installer again."
        info "Spotify is ready at $SPOTIFY_PATH."
    else
        info "Granting write access to Spotify's application folder..."
        "${SUDO[@]}" chmod a+wr /opt/spotify \
            || die "Could not change permissions on /opt/spotify."
        "${SUDO[@]}" chmod -R a+wr /opt/spotify/Apps \
            || die "Could not change permissions on /opt/spotify/Apps."
    fi
}

install_spicetify() {
    local latest_url tag version asset url archive unpack

    info "Finding the latest Spicetify release..."
    latest_url="$(curl -fsSL --retry 3 --proto '=https' --tlsv1.2 \
        -o /dev/null -w '%{url_effective}' "$SPICETIFY_LATEST_URL")" \
        || die "Could not look up the latest Spicetify release."
    tag="${latest_url##*/}"
    [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+([.-][0-9A-Za-z]+)*$ ]] \
        || die "Unexpected Spicetify release tag: $tag"
    version="${tag#v}"
    asset="spicetify-${version}-linux-amd64.tar.gz"
    url="${SPICETIFY_DOWNLOAD_BASE}/${tag}/${asset}"
    archive="${TMP_DIR}/${asset}"
    unpack="${TMP_DIR}/spicetify-unpack"

    info "Downloading Spicetify ${tag}..."
    curl -fL --retry 3 --proto '=https' --tlsv1.2 -o "$archive" "$url" \
        || die "Could not download Spicetify from $url."
    mkdir -p "$unpack"
    tar -xzf "$archive" -C "$unpack" \
        || die "Could not unpack the Spicetify archive."
    [[ -x "$unpack/spicetify" ]] \
        || die "The Spicetify archive does not contain the spicetify executable."

    mkdir -p "$SPICETIFY_DIR"
    cp -a "$unpack/." "$SPICETIFY_DIR/"
    chmod +x "$SPICETIFY_DIR/spicetify"
    export PATH="$SPICETIFY_DIR:$PATH"
    SPICETIFY_VERSION="$tag"
    info "Spicetify ${tag} installed in $SPICETIFY_DIR."
}

add_to_rc() {
    local rc_file="$1"
    local line="$2"

    mkdir -p "$(dirname "$rc_file")"
    if [[ ! -e "$rc_file" ]]; then
        : > "$rc_file"
    fi
    if grep -Fq "$RC_MARKER" "$rc_file"; then
        return 0
    fi

    if [[ -s "$rc_file" && -n "$(tail -c 1 "$rc_file")" ]]; then
        printf '\n' >> "$rc_file"
    fi
    printf '%s\n%s\n' "$RC_MARKER" "$line" >> "$rc_file" \
        || die "Could not update $rc_file. Add $SPICETIFY_DIR to your PATH manually."
    info "Added Spicetify to PATH in $rc_file."
}

configure_shell_path() {
    local shell_name export_line
    shell_name="$(basename "${SHELL:-}")"
    export_line="export PATH=\"\$HOME/.spicetify:\$PATH\""

    case "$shell_name" in
        bash)
            add_to_rc "$HOME/.bashrc" "$export_line"
            if [[ -f "$HOME/.bash_profile" ]]; then
                add_to_rc "$HOME/.bash_profile" "$export_line"
            fi
            ;;
        zsh)
            add_to_rc "${ZDOTDIR:-$HOME}/.zshrc" "$export_line"
            ;;
        fish)
            add_to_rc "$CONFIG_HOME/fish/config.fish" "fish_add_path \"\$HOME/.spicetify\""
            ;;
        *)
            if [[ -e "$HOME/.profile" ]]; then
                add_to_rc "$HOME/.profile" "$export_line"
            else
                warn "Could not detect a shell config file. Add $SPICETIFY_DIR to your PATH manually."
            fi
            ;;
    esac
}

ensure_spotify_prefs() {
    local spotify_pid attempt

    if [[ -s "$SPOTIFY_PREFS_PATH" ]]; then
        info "Found Spotify preferences at $SPOTIFY_PREFS_PATH."
        return 0
    fi

    [[ -t 0 ]] || die "Spicetify needs Spotify to be opened once before patching. Run this installer in an interactive terminal."
    if [[ -z "${DISPLAY:-}" && -z "${WAYLAND_DISPLAY:-}" ]]; then
        die "No graphical session found. Sign in to your desktop, open Spotify once for at least 60 seconds, close it, and run the installer again."
    fi

    printf '\n'
    info "Spotify must run once before Spicetify can patch it."
    printf '%s\n' \
        "Spotify will open now." \
        "  1. Log in to Spotify." \
        "  2. Wait at least 60 seconds." \
        "  3. Close Spotify." \
        "  4. Return to this terminal and press Enter." \
        ""

    if [[ "$SPOTIFY_SOURCE" == "launcher" ]]; then
        spotify-launcher --skip-update >/dev/null 2>&1 &
    else
        "$SPOTIFY_PATH/spotify" >/dev/null 2>&1 &
    fi
    spotify_pid=$!

    if ! read -r -p "Press Enter after you close Spotify: " _; then
        printf '\n'
    fi

    if kill -0 "$spotify_pid" 2>/dev/null; then
        info "Waiting for Spotify to close..."
    fi
    wait "$spotify_pid" 2>/dev/null || true

    for ((attempt = 1; attempt <= 10; attempt++)); do
        [[ -s "$SPOTIFY_PREFS_PATH" ]] && break
        sleep 1
    done
    [[ -s "$SPOTIFY_PREFS_PATH" ]] \
        || die "Spotify did not create $SPOTIFY_PREFS_PATH. Open Spotify, log in, wait 60 seconds, close it, and run the installer again."
    info "Spotify preferences created."
}

configure_spicetify() {
    info "Configuring Spicetify..."
    "$SPICETIFY_DIR/spicetify" config \
        spotify_path "$SPOTIFY_PATH" \
        prefs_path "$SPOTIFY_PREFS_PATH" \
        || die "Could not write the Spicetify configuration."
}

apply_spicetify() {
    info "Backing up and applying Spicetify to Spotify..."
    "$SPICETIFY_DIR/spicetify" auto \
        || die "Spicetify could not patch Spotify. Make sure Spotify is up to date and fully closed, then run this installer again."
}

install_marketplace() {
    local script

    if [[ "$INSTALL_MARKETPLACE" != true ]]; then
        info "Skipping Spicetify Marketplace."
        return 0
    fi

    script="${TMP_DIR}/marketplace-install.sh"
    info "Installing Spicetify Marketplace..."
    curl -fsSL --retry 3 --proto '=https' --tlsv1.2 -o "$script" "$MARKETPLACE_INSTALL_URL" \
        || die "Could not download the Marketplace installer."
    PATH="$SPICETIFY_DIR:$PATH" sh "$script" \
        || die "Marketplace installation failed. Retry manually with: curl -fsSL $MARKETPLACE_INSTALL_URL | sh"
}

print_done() {
    printf '\n'
    info "Installation complete."
    printf '    Spotify:   %s\n' "$SPOTIFY_PATH"
    printf '    Spicetify: %s in %s\n' "$SPICETIFY_VERSION" "$SPICETIFY_DIR"
    printf '%s\n' \
        "Open a new terminal (or reload your shell configuration) to use the spicetify command." \
        "After a Spotify update, run: spicetify backup apply"
    if [[ "$INSTALL_MARKETPLACE" == true ]]; then
        printf '%s\n' "Use the Marketplace tab in Spotify to browse themes and extensions."
    fi
}

main() {
    parse_args "$@"
    require_supported_system
    trap cleanup EXIT

    TMP_DIR="$(mktemp -d)" || die "Could not create a temporary directory."
    setup_privileges
    detect_existing_spotify
    install_packages
    install_spotify_files
    install_spicetify
    configure_shell_path
    ensure_spotify_prefs
    configure_spicetify
    apply_spicetify
    install_marketplace
    print_done
}

main "$@"
