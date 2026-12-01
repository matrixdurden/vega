#!/bin/sh
# Vega installer for Linux and macOS.
#
#   curl -fsSL https://raw.githubusercontent.com/matrixdurden/vega/main/install.sh | sh
#
# Installs the latest release from GitHub. Set VEGA_VERSION=v0.4.0 to pick a
# specific one. On Linux it uses the .deb (apt) or .rpm (dnf/zypper) package
# when it can, so system dependencies come along, and falls back to the
# AppImage in ~/.local/bin otherwise. On macOS it copies Vega.app to
# /Applications.
#
# Everything lives inside main() so a half-downloaded script never runs.

set -eu

REPO="matrixdurden/vega"

say()  { printf '\033[1;35m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mwarning:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }
has()  { command -v "$1" >/dev/null 2>&1; }

fetch() {
    # fetch URL [OUTPUT]
    if has curl; then
        if [ $# -ge 2 ]; then curl -fL --progress-bar -o "$2" "$1"; else curl -fsSL "$1"; fi
    elif has wget; then
        if [ $# -ge 2 ]; then wget -q --show-progress -O "$2" "$1"; else wget -qO- "$1"; fi
    else
        die "curl or wget is needed"
    fi
}

sudo_cmd() {
    if [ "$(id -u)" -eq 0 ]; then "$@"
    elif has sudo; then sudo "$@"
    else die "this step needs root and sudo is not installed: $*"
    fi
}

# Prints the download URL of the first release asset whose name matches the
# extended regex $1.
asset_url() {
    printf '%s\n' "$RELEASE_JSON" \
        | grep -o '"browser_download_url": *"[^"]*"' \
        | sed 's/.*"\(https[^"]*\)"$/\1/' \
        | grep -E "$1" \
        | head -n 1
}

install_linux() {
    arch=$(uname -m)
    [ "$arch" = "x86_64" ] || die "Linux builds are x86_64 only for now (this machine is $arch). Build from source: https://github.com/$REPO#building-from-source"

    if has apt-get && has dpkg; then
        url=$(asset_url '_amd64\.deb$')
        if [ -n "$url" ]; then
            file="$TMP/vega.deb"
            say "Downloading $(basename "$url")"
            fetch "$url" "$file"
            say "Installing with apt (may ask for your password)"
            sudo_cmd apt-get install -y "$file"
            return
        fi
    fi

    if has dnf || has zypper; then
        url=$(asset_url '\.x86_64\.rpm$')
        if [ -n "$url" ]; then
            file="$TMP/vega.rpm"
            say "Downloading $(basename "$url")"
            fetch "$url" "$file"
            say "Installing the rpm (may ask for your password)"
            if has dnf; then sudo_cmd dnf install -y "$file"
            else sudo_cmd zypper --non-interactive install --allow-unsigned-rpm "$file"
            fi
            return
        fi
    fi

    url=$(asset_url '_amd64\.AppImage$')
    [ -n "$url" ] || die "no Linux build in this release"
    bin="$HOME/.local/bin"
    mkdir -p "$bin" "$HOME/.local/share/applications"
    say "Downloading $(basename "$url")"
    fetch "$url" "$bin/vega"
    chmod +x "$bin/vega"
    cat > "$HOME/.local/share/applications/vega.desktop" <<EOF
[Desktop Entry]
Name=Vega
Comment=Fast, simple, open source Minecraft launcher
Exec=$bin/vega
Icon=applications-games
Terminal=false
Type=Application
Categories=Game;
EOF
    case ":$PATH:" in
        *":$bin:"*) ;;
        *) warn "$bin is not on your PATH; start Vega from the app menu or add it to PATH" ;;
    esac
    has fusermount || has fusermount3 || warn "AppImages need FUSE; on Debian/Ubuntu run: sudo apt install libfuse2"
}

install_macos() {
    case "$(uname -m)" in
        arm64) pattern='_aarch64\.dmg$' ;;
        x86_64) pattern='_x64\.dmg$' ;;
        *) die "unsupported Mac: $(uname -m)" ;;
    esac
    url=$(asset_url "$pattern")
    [ -n "$url" ] || die "no macOS build for this Mac in this release"

    file="$TMP/vega.dmg"
    say "Downloading $(basename "$url")"
    fetch "$url" "$file"

    mnt="$TMP/mnt"
    mkdir -p "$mnt"
    hdiutil attach -nobrowse -quiet -mountpoint "$mnt" "$file"
    app=$(find "$mnt" -maxdepth 1 -name '*.app' | head -n 1)
    [ -n "$app" ] || { hdiutil detach -quiet "$mnt"; die "no app found in the disk image"; }

    dest="/Applications"
    [ -w "$dest" ] || dest="$HOME/Applications"
    mkdir -p "$dest"
    say "Copying Vega.app to $dest"
    rm -rf "$dest/Vega.app"
    cp -R "$app" "$dest/"
    hdiutil detach -quiet "$mnt"
}

main() {
    TMP=$(mktemp -d)
    trap 'rm -rf "$TMP"' EXIT INT TERM

    version="${VEGA_VERSION:-latest}"
    if [ "$version" = "latest" ]; then
        api="https://api.github.com/repos/$REPO/releases/latest"
    else
        api="https://api.github.com/repos/$REPO/releases/tags/$version"
    fi

    say "Looking up Vega $version"
    RELEASE_JSON=$(fetch "$api") || die "could not reach GitHub, or there is no published release yet"
    tag=$(printf '%s\n' "$RELEASE_JSON" | grep -o '"tag_name": *"[^"]*"' | head -n 1 | sed 's/.*"\([^"]*\)"$/\1/')

    case "$(uname -s)" in
        Linux) install_linux ;;
        Darwin) install_macos ;;
        *) die "unsupported system $(uname -s). On Windows run in PowerShell: irm https://raw.githubusercontent.com/$REPO/main/install.ps1 | iex" ;;
    esac

    say "Vega ${tag:-} is installed. Have fun!"
}

main "$@"
