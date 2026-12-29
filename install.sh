#!/usr/bin/env bash
#
# mac-i3-setup: One-click pure-keyboard i3/Omarchy desktop bootstrapper for Apple Silicon macOS
# Zero Homebrew dependency. Modular & idempotent.
#
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOCAL_BIN="$HOME/.local/bin"
THEMES_DIR="$HOME/.config/tai-themes"
GHOSTTY_DIR="$HOME/.config/ghostty"
OMARCHY_THEMES_REPO="${OMARCHY_THEMES_REPO:-git@github.com:Auntie233/omarchy-themes.git}"
WORK_TMP="$(mktemp -d /tmp/mac-i3-setup.XXXXXX)"

cleanup() {
    hdiutil detach "$WORK_TMP/mnt" >/dev/null 2>&1 || true
    rm -rf "$WORK_TMP"
}
trap cleanup EXIT

# Default module flags
DO_WM=0
DO_TERMINAL=0
DO_LAUNCHER=0
DO_THEMES=0
DO_CLI=0
DO_DB=0
DO_DOCK=0
DO_WALLPAPERS=1

usage() {
    cat <<'EOF'
Usage: ./install.sh [options]

Without options (or with --all), installs the full macOS i3/Omarchy desktop stack.

Options:
  --all            Install everything (default)
  --wm             Install AeroSpace + build JankyBorders + deploy ~/.aerospace.toml
  --terminal       Install Ghostty + deploy borderless translucent config
  --launcher       Build & install native Swift TaiLauncher.app + CLI app wrappers
  --themes         Deploy 7 Tai themes, generate Terminal profiles, fetch wallpapers
  --cli            Install Antigravity CLI (agy) + OpenAI Codex CLI (codex)
  --db             Install Beekeeper Studio + LazySQL + Tiny RDM
  --dock           Configure compact macOS Dock (36px, always visible, no recents)
  --configs-only   Only deploy configs, scripts, TaiLauncher, and themes (skip app downloads)
  --no-wallpapers  Skip cloning private omarchy-themes repo for wallpapers
  -h, --help       Show this help
EOF
}

if [ "$#" -eq 0 ]; then
    DO_WM=1; DO_TERMINAL=1; DO_LAUNCHER=1; DO_THEMES=1; DO_CLI=1; DO_DB=1; DO_DOCK=1
else
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --all)           DO_WM=1; DO_TERMINAL=1; DO_LAUNCHER=1; DO_THEMES=1; DO_CLI=1; DO_DB=1; DO_DOCK=1 ;;
            --wm)            DO_WM=1 ;;
            --terminal)      DO_TERMINAL=1 ;;
            --launcher)      DO_LAUNCHER=1 ;;
            --themes)        DO_THEMES=1 ;;
            --cli)           DO_CLI=1 ;;
            --db)            DO_DB=1 ;;
            --dock)          DO_DOCK=1 ;;
            --configs-only)  DO_LAUNCHER=1; DO_THEMES=1; DO_WM=2; DO_TERMINAL=2; DO_DOCK=1 ;;
            --no-wallpapers) DO_WALLPAPERS=0 ;;
            -h|--help)       usage; exit 0 ;;
            *)               echo "Unknown option: $1" >&2; usage; exit 1 ;;
        esac
        shift
    done
fi

log() { printf '\n==> %s\n' "$1"; }

render_tmpl() {
    local src="$1" dst="$2"
    mkdir -p "$(dirname "$dst")"
    python3 -c '
import pathlib, sys
src, dst, home = sys.argv[1], sys.argv[2], sys.argv[3]
pathlib.Path(dst).write_text(pathlib.Path(src).read_text(encoding="utf-8").replace("__HOME__", home), encoding="utf-8")
' "$src" "$dst" "$HOME"
}

ensure_path() {
    mkdir -p "$LOCAL_BIN"
    local line='export PATH="$HOME/.local/bin:$PATH"'
    for rc in "$HOME/.zshrc" "$HOME/.zprofile"; do
        touch "$rc"
        if ! grep -Fq '.local/bin' "$rc"; then
            printf '\n%s\n' "$line" >> "$rc"
        fi
    done
    export PATH="$LOCAL_BIN:$PATH"
}

check_prereqs() {
    if [ "$(uname -s)" != "Darwin" ]; then
        echo "Error: macOS only." >&2
        exit 1
    fi
    if ! xcode-select -p >/dev/null 2>&1; then
        echo "Error: Xcode Command Line Tools required. Run: xcode-select --install" >&2
        exit 1
    fi
}

install_dmg_app() {
    local url="$1" app_name="$2" clear_quarantine="${3:-0}"
    local dmg="$WORK_TMP/$(basename "$app_name" .app).dmg"
    local mnt="$WORK_TMP/mnt"
    rm -rf "$mnt"
    curl -fL -o "$dmg" "$url"
    hdiutil attach -nobrowse -readonly -mountpoint "$mnt" "$dmg" >/dev/null
    ditto "$mnt/$app_name" "/Applications/$app_name"
    hdiutil detach "$mnt" >/dev/null
    if [ "$clear_quarantine" = "1" ]; then
        xattr -dr com.apple.quarantine "/Applications/$app_name" 2>/dev/null || true
    fi
    rm -f "$dmg"
}

github_latest_asset() {
    local repo="$1" pattern="$2"
    curl -fsSL "https://api.github.com/repos/$repo/releases/latest" | python3 -c '
import json, re, sys
pat = re.compile(sys.argv[1], re.I)
data = json.load(sys.stdin)
for a in data.get("assets", []):
    if pat.search(a["name"]):
        print(a["browser_download_url"])
        sys.exit(0)
sys.exit(1)
' "$pattern"
}

install_wm() {
    if [ "$DO_WM" -eq 1 ]; then
        log "Installing AeroSpace (latest GitHub release)..."
        local url
        url="$(github_latest_asset "nikitabobko/AeroSpace" '^AeroSpace-v.*\.zip$')"
        curl -fL -o "$WORK_TMP/aerospace.zip" "$url"
        ditto -xk "$WORK_TMP/aerospace.zip" "$WORK_TMP/aerospace-ext"
        local top
        top="$(find "$WORK_TMP/aerospace-ext" -maxdepth 1 -type d -name 'AeroSpace-*' | head -n 1)"
        ditto "$top/AeroSpace.app" "/Applications/AeroSpace.app"
        cp "$top/bin/aerospace" "$LOCAL_BIN/aerospace"
        chmod +x "$LOCAL_BIN/aerospace"
        xattr -dr com.apple.quarantine "/Applications/AeroSpace.app" 2>/dev/null || true

        log "Building and installing JankyBorders (latest GitHub release)..."
        local jb_tar
        jb_tar="$(curl -fsSL "https://api.github.com/repos/FelixKratz/JankyBorders/releases/latest" | python3 -c 'import json,sys; print(json.load(sys.stdin)["tarball_url"])')"
        curl -fL -o "$WORK_TMP/jankyborders.tar.gz" "$jb_tar"
        mkdir -p "$WORK_TMP/jb-src"
        tar -xzf "$WORK_TMP/jankyborders.tar.gz" -C "$WORK_TMP/jb-src" --strip-components=1
        make -C "$WORK_TMP/jb-src"
        cp "$WORK_TMP/jb-src/bin/borders" "$LOCAL_BIN/borders"
        chmod +x "$LOCAL_BIN/borders"
    fi

    log "Deploying ~/.aerospace.toml, tai-quit-app, and tai-mode..."
    render_tmpl "$REPO_DIR/aerospace/aerospace.toml.tmpl" "$HOME/.aerospace.toml"
    install -m 755 "$REPO_DIR/bin/tai-quit-app" "$LOCAL_BIN/tai-quit-app"
    install -m 755 "$REPO_DIR/bin/tai-mode" "$LOCAL_BIN/tai-mode"
    if [ -x "$LOCAL_BIN/aerospace" ]; then
        "$LOCAL_BIN/aerospace" reload-config 2>/dev/null || true
    fi
}

install_terminal() {
    if [ "$DO_TERMINAL" -eq 1 ]; then
        log "Installing Ghostty (latest Homebrew cask release)..."
        local url
        url="$(curl -fsSL "https://formulae.brew.sh/api/cask/ghostty.json" | python3 -c 'import json,sys; print(json.load(sys.stdin)["url"])')"
        install_dmg_app "$url" "Ghostty.app" 0

        log "Installing Inconsolata + Sarasa Term SC fonts for Ghostty..."
        mkdir -p "$HOME/Library/Fonts"
        if ! ls "$HOME/Library/Fonts"/Inconsolata*.ttf >/dev/null 2>&1; then
            curl -fL -o "$HOME/Library/Fonts/Inconsolata-Variable.ttf" \
                "https://raw.githubusercontent.com/google/fonts/main/ofl/inconsolata/Inconsolata%5Bwdth%2Cwght%5D.ttf"
        fi
        if ! ls "$HOME/Library/Fonts"/SarasaTermSC-*.ttf >/dev/null 2>&1; then
            local font_url
            font_url="$(github_latest_asset "be5invis/Sarasa-Gothic" '^SarasaTermSC-TTF-Unhinted-.*\.7z$')"
            curl -fL -o "$WORK_TMP/sarasa-font.7z" "$font_url"
            mkdir -p "$WORK_TMP/sarasa-ext"
            tar -xf "$WORK_TMP/sarasa-font.7z" -C "$WORK_TMP/sarasa-ext"
            cp "$WORK_TMP/sarasa-ext"/*.ttf "$HOME/Library/Fonts/"
        fi
    fi

    log "Deploying Ghostty borderless translucent config and single-instance launcher..."
    render_tmpl "$REPO_DIR/ghostty/config.tmpl" "$GHOSTTY_DIR/config"
    install -m 755 "$REPO_DIR/bin/tai-ghostty" "$LOCAL_BIN/tai-ghostty"
    if [ -x "/Applications/Ghostty.app/Contents/MacOS/ghostty" ]; then
        /Applications/Ghostty.app/Contents/MacOS/ghostty +validate-config
    fi
}

install_cli() {
    log "Installing Antigravity CLI (agy)..."
    if [ ! -x "$LOCAL_BIN/agy" ]; then
        curl -fsSL https://antigravity.google/cli/install.sh | bash
    else
        echo "  agy already installed at $LOCAL_BIN/agy"
    fi

    log "Installing OpenAI Codex CLI (standalone package)..."
    if [ ! -x "$LOCAL_BIN/codex" ]; then
        curl -fsSL https://chatgpt.com/codex/install.sh | CODEX_NON_INTERACTIVE=true sh
    else
        echo "  codex already installed at $LOCAL_BIN/codex"
    fi
}

install_db_tools() {
    log "Installing Beekeeper Studio (Apple Silicon)..."
    local bks_url
    bks_url="$(github_latest_asset "beekeeper-studio/beekeeper-studio" 'arm64\.dmg$')"
    install_dmg_app "$bks_url" "Beekeeper Studio.app" 0

    log "Installing LazySQL (Apple Silicon)..."
    local lsql_url
    lsql_url="$(github_latest_asset "jorgerojas26/lazysql" 'Darwin_arm64\.tar\.gz$')"
    curl -fL -o "$WORK_TMP/lazysql.tar.gz" "$lsql_url"
    tar -xzf "$WORK_TMP/lazysql.tar.gz" -C "$WORK_TMP" lazysql
    install -m 755 "$WORK_TMP/lazysql" "$LOCAL_BIN/lazysql"

    log "Installing Tiny RDM (Apple Silicon)..."
    local rdm_url
    rdm_url="$(github_latest_asset "tiny-craft/tiny-rdm" 'mac_arm64\.dmg$')"
    install_dmg_app "$rdm_url" "Tiny RDM.app" 1
    codesign --verify --deep --strict "/Applications/Tiny RDM.app" 2>/dev/null || \
        codesign --force --deep --sign - "/Applications/Tiny RDM.app"
}

install_themes() {
    log "Deploying 7 Tai · Omarchy macOS themes..."
    mkdir -p "$THEMES_DIR/wallpapers" "$THEMES_DIR/terminal-profiles"
    render_tmpl "$REPO_DIR/themes/themes.json.tmpl" "$THEMES_DIR/themes.json"
    install -m 755 "$REPO_DIR/bin/tai-theme" "$LOCAL_BIN/tai-theme"

    log "Generating native macOS Terminal .terminal profiles..."
    swift "$REPO_DIR/themes/gen-terminal-profiles.swift"

    if [ "$DO_WALLPAPERS" -eq 1 ]; then
        log "Fetching wallpapers from $OMARCHY_THEMES_REPO ..."
        if git clone --depth 1 "$OMARCHY_THEMES_REPO" "$WORK_TMP/omarchy-themes" 2>/dev/null; then
            for pair in \
                "tai-night-ferry:1-night-ferry.jpg:night-ferry.jpg" \
                "tai-last-credit:1-last-credit.jpg:last-credit.jpg" \
                "tai-snow-pass:1-snow-pass.jpg:snow-pass.jpg" \
                "tai-sunday-attic:1-sunday-attic.jpg:sunday-attic.jpg" \
                "tai-celestial-engine:1-celestial-engine.jpg:celestial-engine.jpg" \
                "tai-snow-gate:1-snow-gate.jpg:snow-gate.jpg" \
                "tai-sunrail:01-sunrail.png:sunrail.png"
            do
                IFS=':' read -r tdir src dst <<< "$pair"
                if [ -f "$WORK_TMP/omarchy-themes/themes/$tdir/backgrounds/$src" ]; then
                    cp "$WORK_TMP/omarchy-themes/themes/$tdir/backgrounds/$src" "$THEMES_DIR/wallpapers/$dst"
                fi
            done
            echo "  Wallpapers copied to $THEMES_DIR/wallpapers/"
        else
            echo "  [warn] Could not clone $OMARCHY_THEMES_REPO (check SSH key or set OMARCHY_THEMES_REPO)."
            echo "         Colors, borders, and Terminal/Ghostty themes still work without wallpapers."
        fi
    fi

    "$LOCAL_BIN/tai-theme" set tai-night-ferry || true
}

install_launcher() {
    log "Building native Swift TaiLauncher.app..."
    render_tmpl "$REPO_DIR/launcher/launcher.json.tmpl" "$THEMES_DIR/launcher.json"
    install -m 755 "$REPO_DIR/bin/tai-launcher" "$LOCAL_BIN/tai-launcher"

    local app="/Applications/TaiLauncher.app"
    mkdir -p "$app/Contents/MacOS"
    swiftc -O -framework AppKit "$REPO_DIR/launcher/TaiLauncher.swift" -o "$app/Contents/MacOS/TaiLauncher"
    cat > "$app/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>TaiLauncher</string>
    <key>CFBundleIdentifier</key>
    <string>local.maci3.tai-launcher</string>
    <key>CFBundleVersion</key>
    <string>1.0</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleExecutable</key>
    <string>TaiLauncher</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
EOF
    codesign --force --deep --sign - "$app"

    log "Building Ghostty CLI launcher wrappers (Codex CLI / Antigravity CLI / LazySQL)..."
    python3 "$REPO_DIR/bin/make-cli-launchers.py"

    pkill -x TaiLauncher 2>/dev/null || true
    nohup "$app/Contents/MacOS/TaiLauncher" >/dev/null 2>&1 &
}

configure_dock() {
    log "Configuring compact macOS Dock (36px, always visible)..."
    defaults write com.apple.dock autohide -bool false
    defaults write com.apple.dock tilesize -int 36
    defaults write com.apple.dock magnification -bool false
    defaults write com.apple.dock show-recents -bool false
    killall Dock 2>/dev/null || true
    # Restart AeroSpace so it picks up the new Dock visibleFrame height immediately
    if [ -x "$LOCAL_BIN/aerospace" ] && pgrep -x AeroSpace >/dev/null 2>&1; then
        sleep 0.5
        "$LOCAL_BIN/aerospace" quit-server 2>/dev/null || true
        sleep 0.5
        open -a /Applications/AeroSpace.app 2>/dev/null || true
    fi
}

main() {
    check_prereqs
    ensure_path
    [ "$DO_WM" -gt 0 ]       && install_wm
    [ "$DO_TERMINAL" -gt 0 ] && install_terminal
    [ "$DO_CLI" -gt 0 ]      && install_cli
    [ "$DO_DB" -gt 0 ]       && install_db_tools
    [ "$DO_THEMES" -gt 0 ]   && install_themes
    [ "$DO_LAUNCHER" -gt 0 ] && install_launcher
    [ "$DO_DOCK" -gt 0 ]     && configure_dock

    cat <<'EOF'

========================================================================
Done! Next steps on a fresh Mac:
  1. Launch AeroSpace.app and grant Accessibility permission in:
     System Settings -> Privacy & Security -> Accessibility
  2. Open a new terminal (or press Option + Enter) to load ~/.zshrc PATH
  3. Press Option + D for TaiLauncher (apps + 7 themes)
  4. Run `tai-theme list` to switch between the 7 macOS themes anytime
========================================================================
EOF
}

main
