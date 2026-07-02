#!/usr/bin/env bash
# ============================================================
#  Post-install script — Arch Linux + Hyprland
#  ThinkPad X1 Carbon Gen 10  (2.8K OLED 2880×1800 @ 90 Hz)
# ============================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="$SCRIPT_DIR/configs"
SCRIPTS_DIR="$SCRIPT_DIR/scripts"

# ── Colours ──────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; RESET='\033[0m'

log()  { echo -e "${GREEN}[+]${RESET} $*"; }
warn() { echo -e "${YELLOW}[!]${RESET} $*"; }
err()  { echo -e "${RED}[✗]${RESET} $*"; exit 1; }
step() { echo -e "\n${CYAN}══ $* ══${RESET}"; }

# ── Root guard ───────────────────────────────────────────────
[[ $EUID -eq 0 ]] && err "Do NOT run as root. Script will use sudo when needed."

# ── AUR helper ───────────────────────────────────────────────
ensure_aur_helper() {
    if command -v yay &>/dev/null; then
        AUR="yay"
    elif command -v paru &>/dev/null; then
        AUR="paru"
    else
        warn "No AUR helper found — installing yay"
        sudo pacman -S --needed --noconfirm git base-devel
        git clone https://aur.archlinux.org/yay.git /tmp/yay-build
        (cd /tmp/yay-build && makepkg -si --noconfirm)
        AUR="yay"
    fi
    log "AUR helper: $AUR"
}

# ── 1. System packages ────────────────────────────────────────
install_packages() {
    step "Installing packages"

    PACMAN_PKGS=(
        # Hyprland ecosystem
        hyprland
        hyprpaper
        hyprlock
        hypridle
        xdg-desktop-portal-hyprland

        # Bar & launcher
        waybar
        wofi

        # Fonts (needed by waybar icons)
        ttf-font-awesome
        ttf-jetbrains-mono-nerd
        noto-fonts
        noto-fonts-emoji

        # Display / brightness / idle
        wlr-randr
        brightnessctl
        ddcutil
        swayidle

        # Notifications
        dunst
        libnotify

        # Screenshot
        grim
        slurp
        swappy

        # Clipboard
        wl-clipboard
        cliphist

        # Terminal (fallback)
        kitty

        # Audio
        pipewire
        pipewire-pulse
        wireplumber
        pavucontrol

        # Misc
        polkit-gnome
        network-manager-applet
        blueman
        python
        jq
        curl
        git
    )

    AUR_PKGS=(
        hyprshot
        wlogout
    )

    sudo pacman -Syu --needed --noconfirm "${PACMAN_PKGS[@]}"
    $AUR -S --needed --noconfirm "${AUR_PKGS[@]}"
    log "Packages installed."
}

# ── 2. Hyprland config ────────────────────────────────────────
setup_hyprland() {
    step "Configuring Hyprland"

    HYPR_CFG="$HOME/.config/hypr"
    mkdir -p "$HYPR_CFG"

    cp -f "$CONFIG_DIR/hypr/hyprland.conf"   "$HYPR_CFG/hyprland.conf"
    cp -f "$CONFIG_DIR/hypr/hyprpaper.conf"  "$HYPR_CFG/hyprpaper.conf"
    cp -f "$CONFIG_DIR/hypr/hyprlock.conf"   "$HYPR_CFG/hyprlock.conf"
    cp -f "$CONFIG_DIR/hypr/hypridle.conf"   "$HYPR_CFG/hypridle.conf"

    log "Hyprland config deployed."
}

# ── 3. Waybar ─────────────────────────────────────────────────
setup_waybar() {
    step "Configuring Waybar"

    WB_CFG="$HOME/.config/waybar"
    mkdir -p "$WB_CFG"

    cp -f "$CONFIG_DIR/waybar/config.jsonc" "$WB_CFG/config.jsonc"
    cp -f "$CONFIG_DIR/waybar/style.css"    "$WB_CFG/style.css"

    log "Waybar config deployed."
}

# ── 4. Wofi ───────────────────────────────────────────────────
setup_wofi() {
    step "Configuring Wofi"

    WOFI_CFG="$HOME/.config/wofi"
    mkdir -p "$WOFI_CFG"

    cp -f "$CONFIG_DIR/wofi/config" "$WOFI_CFG/config"
    cp -f "$CONFIG_DIR/wofi/style.css" "$WOFI_CFG/style.css"

    log "Wofi config deployed."
}

# ── 5. Dunst ─────────────────────────────────────────────────
setup_dunst() {
    step "Configuring Dunst"

    DUNST_CFG="$HOME/.config/dunst"
    mkdir -p "$DUNST_CFG"
    cp -f "$CONFIG_DIR/dunst/dunstrc" "$DUNST_CFG/dunstrc"

    log "Dunst config deployed."
}

# ── 6. OLED protection ────────────────────────────────────────
setup_oled_protect() {
    step "Installing OLED protection script"

    LOCAL_BIN="$HOME/.local/bin"
    mkdir -p "$LOCAL_BIN"

    cp -f "$SCRIPTS_DIR/oled-protect.sh" "$LOCAL_BIN/oled-protect"
    chmod +x "$LOCAL_BIN/oled-protect"

    # Systemd user service so it auto-starts with the session
    SYSTEMD_USER="$HOME/.config/systemd/user"
    mkdir -p "$SYSTEMD_USER"
    cp -f "$SCRIPTS_DIR/oled-protect.service" "$SYSTEMD_USER/oled-protect.service"

    systemctl --user daemon-reload
    systemctl --user enable --now oled-protect.service

    log "OLED protection service enabled."
}

# ── 7. PATH ───────────────────────────────────────────────────
setup_path() {
    SHELL_RC=""
    if [[ "$SHELL" == *"zsh"* ]]; then
        SHELL_RC="$HOME/.zshrc"
    elif [[ "$SHELL" == *"bash"* ]]; then
        SHELL_RC="$HOME/.bashrc"
    fi

    if [[ -n "$SHELL_RC" ]] && ! grep -q '\.local/bin' "$SHELL_RC" 2>/dev/null; then
        echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$SHELL_RC"
        log "Added ~/.local/bin to PATH in $SHELL_RC"
    fi
}

# ── 8. Wallpaper placeholder ──────────────────────────────────
setup_wallpaper_dir() {
    mkdir -p "$HOME/Pictures/wallpapers"
    if [[ ! -f "$HOME/Pictures/wallpapers/default.jpg" ]]; then
        warn "No wallpaper found. Place a wallpaper at ~/Pictures/wallpapers/default.jpg"
        warn "Then run: hyprctl hyprpaper wallpaper 'eDP-1,~/Pictures/wallpapers/default.jpg'"
    fi
}

# ─────────────────────────────────────────────────────────────
# MAIN
# ─────────────────────────────────────────────────────────────
main() {
    echo -e "${CYAN}"
    echo "  ╔══════════════════════════════════════════════╗"
    echo "  ║  ThinkPad X1 G10 · Hyprland Post-Install     ║"
    echo "  ╚══════════════════════════════════════════════╝"
    echo -e "${RESET}"

    ensure_aur_helper
    install_packages
    setup_hyprland
    setup_waybar
    setup_wofi
    setup_dunst
    setup_oled_protect
    setup_path
    setup_wallpaper_dir

    echo ""
    log "All done! Log out and start Hyprland, or run: Hyprland"
    warn "Place a wallpaper at ~/Pictures/wallpapers/default.jpg before first launch."
}

main "$@"
