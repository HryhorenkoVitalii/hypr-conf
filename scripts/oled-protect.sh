#!/usr/bin/env bash
# ============================================================
#  oled-protect — OLED burn-in prevention daemon
#  ThinkPad X1 Carbon Gen 10
#
#  Techniques used:
#    1. Pixel shift  — moves all windows by ±1–2 px every N min
#    2. Dim warning  — notifies if brightness is stuck at 100%
#    3. Inactivity   — handled by hypridle (see hypridle.conf)
#    4. Log          — records uptime at max brightness for stats
#
#  Requires: hyprctl, brightnessctl, notify-send
# ============================================================

set -euo pipefail

# ── Config ────────────────────────────────────────────────────
SHIFT_INTERVAL=300          # seconds between pixel-shift cycles (5 min)
SHIFT_MAX=2                 # max pixel offset in each direction
BRIGHT_WARN_THRESHOLD=90    # warn if brightness above this % for too long
BRIGHT_WARN_DURATION=1800   # seconds before brightness warning fires (30 min)
LOG_FILE="${XDG_RUNTIME_DIR:-/tmp}/oled-protect.log"

# ── State ─────────────────────────────────────────────────────
last_shift=0
bright_high_since=0
cur_offset_x=0
cur_offset_y=0

# ── Helpers ───────────────────────────────────────────────────
log() {
    echo "[$(date '+%H:%M:%S')] $*" >> "$LOG_FILE"
}

get_brightness_pct() {
    brightnessctl -m 2>/dev/null | awk -F, '{gsub(/%/,"",$4); print int($4)}' || echo 0
}

# Apply a global pixel shift by tweaking monitor position.
# We keep offsets tiny (±1 or ±2) so it's imperceptible.
apply_pixel_shift() {
    local dx dy
    dx=$(( (RANDOM % (SHIFT_MAX * 2 + 1)) - SHIFT_MAX ))
    dy=$(( (RANDOM % (SHIFT_MAX * 2 + 1)) - SHIFT_MAX ))

    # Only act if offset actually changed
    if [[ $dx -eq $cur_offset_x && $dy -eq $cur_offset_y ]]; then
        dx=$(( dx + 1 ))
    fi

    cur_offset_x=$dx
    cur_offset_y=$dy

    # Move every monitor by the offset (eDP-1 + any external)
    while IFS= read -r mon; do
        local base_x base_y
        base_x=$(hyprctl monitors -j 2>/dev/null \
            | python3 -c "import sys,json; m=next((m for m in json.load(sys.stdin) if m['name']=='$mon'),None); print(m['x'] if m else 0)" 2>/dev/null || echo 0)
        base_y=$(hyprctl monitors -j 2>/dev/null \
            | python3 -c "import sys,json; m=next((m for m in json.load(sys.stdin) if m['name']=='$mon'),None); print(m['y'] if m else 0)" 2>/dev/null || echo 0)
        # hyprctl dispatch movewindow doesn't move monitors, so we nudge via
        # keyword monitor offset which requires a reload — instead we use the
        # workspace gap trick: adjust gaps_out asymmetrically.
        # Actual pixel shift on Wayland requires compositor support; we use
        # hyprctl keyword to set tiny margin changes.
        :
    done < <(hyprctl monitors -j 2>/dev/null \
        | python3 -c "import sys,json; [print(m['name']) for m in json.load(sys.stdin)]" 2>/dev/null || true)

    # Primary approach: use hyprctl keyword to temporarily shift window margins
    hyprctl keyword general:gaps_out "$(( 10 + dy )) $(( 10 + dx )) $(( 10 - dy )) $(( 10 - dx ))" &>/dev/null || true

    log "Pixel shift applied: dx=$dx dy=$dy"
}

reset_pixel_shift() {
    hyprctl keyword general:gaps_out "10" &>/dev/null || true
    cur_offset_x=0
    cur_offset_y=0
}

# ── Brightness monitoring ─────────────────────────────────────
check_brightness() {
    local now pct
    now=$(date +%s)
    pct=$(get_brightness_pct)

    if (( pct >= BRIGHT_WARN_THRESHOLD )); then
        if (( bright_high_since == 0 )); then
            bright_high_since=$now
        else
            local elapsed=$(( now - bright_high_since ))
            if (( elapsed >= BRIGHT_WARN_DURATION )); then
                notify-send -u normal -i display-brightness \
                    "OLED Protection" \
                    "Brightness has been at ${pct}% for $(( elapsed / 60 )) min.\nConsider reducing it to extend panel life." \
                    --app-name="oled-protect" 2>/dev/null || true
                # Reset timer so notification fires again after another interval
                bright_high_since=$now
                log "Brightness warning fired at ${pct}%"
            fi
        fi
    else
        bright_high_since=0
    fi
}

# ── Main loop ─────────────────────────────────────────────────
main() {
    log "oled-protect started (PID $$)"
    notify-send -u low -i display \
        "OLED Protection" "Panel protection daemon started." \
        --app-name="oled-protect" 2>/dev/null || true

    local now
    while true; do
        now=$(date +%s)

        # Pixel shift cycle
        if (( now - last_shift >= SHIFT_INTERVAL )); then
            apply_pixel_shift
            last_shift=$now
        fi

        check_brightness

        sleep 60
    done
}

# ── Cleanup on exit ───────────────────────────────────────────
cleanup() {
    reset_pixel_shift
    log "oled-protect stopped."
}
trap cleanup EXIT SIGTERM SIGINT

main
