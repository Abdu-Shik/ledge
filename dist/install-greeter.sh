#!/usr/bin/env bash
# ledge login greeter (greetd + Hyprland + Quickshell), styled like the lock screen.
#
#   dist/install-greeter.sh preview     run it in a window in this session (no root, never logs in)
#   sudo dist/install-greeter.sh        install / update files and config (GDM stays the login manager)
#   sudo dist/install-greeter.sh enable switch the login manager: GDM off, greetd on (next boot)
#   sudo dist/install-greeter.sh disable back to GDM (next boot)
#
# Rescue if the greeter ever fails to start: Ctrl+Alt+F3, log in on the text console, then
#   sudo dist/install-greeter.sh disable && sudo reboot
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
share=/usr/share/ledge-greeter
state=/var/lib/ledge-greeter
mode="${1:-install}"

# greeter/ plus the icon component it shares with the shell.
assemble() {
    local dest="$1"
    mkdir -p "$dest"
    cp -f "$root"/greeter/*.qml "$root"/greeter/qmldir "$dest"/
    # The greeter has its own Theme beside Icon.qml; drop the shell's qs.* imports.
    sed '/^import qs\./d' "$root"/components/Icon.qml > "$dest"/Icon.qml
}

# Palette and wallpaper, read from the user's ledge state.
snapshot() {
    local home="$1" dest="$2"
    cp -f "$home/.config/ledge/colors.json" "$dest/colors.json" 2>/dev/null || true
    local wp
    wp=$(sed -n 's/.*"path" *: *"\([^"]*\)".*/\1/p' "$home/.config/ledge/wallpaper.json" 2>/dev/null || true)
    [ -n "$wp" ] && [ -f "$wp" ] || wp="$root/assets/wallpaper.jpg"
    cp -f "$wp" "$dest/wallpaper"
}

case "$mode" in
preview)
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    assemble "$tmp/app"
    mkdir -p "$tmp/state/state"
    snapshot "$HOME" "$tmp/state"
    LEDGE_GREETER_STATE="$tmp/state" qs -p "$tmp/app/shell.qml"
    exit 0
    ;;
install | enable | disable) ;;
*) echo "usage: $0 [preview|install|enable|disable]" >&2; exit 2 ;;
esac

[ "$(id -u)" -eq 0 ] || { echo "run with sudo" >&2; exit 1; }
user="${SUDO_USER:?run with sudo from your own account}"
home="$(getent passwd "$user" | cut -d: -f6)"

case "$mode" in
enable)
    [ -f /etc/greetd/config.toml ] && grep -q ledge-greeter /etc/greetd/config.toml \
        || { echo "install first: sudo $0" >&2; exit 1; }
    systemctl disable gdm.service
    systemctl enable greetd.service
    echo "greetd enabled, GDM disabled. Reboot to use the ledge greeter."
    echo "Rescue: Ctrl+Alt+F3, log in, sudo $0 disable && sudo reboot"
    exit 0
    ;;
disable)
    systemctl disable greetd.service
    systemctl enable gdm.service
    echo "GDM enabled again. Reboot to switch back."
    exit 0
    ;;
esac

# --- install / update ---
pacman -S --needed --noconfirm greetd hyprland

assemble "$share"
cp -f "$root/dist/greeter-hyprland.lua" "$share/hyprland.lua"
install -m 755 "$root/dist/greeter-session.sh" "$share/session.sh"

# Fonts: the shell's live in the user's home, which the greeter user cannot read.
if [ -d "$home/.local/share/fonts/ledge" ]; then
    mkdir -p /usr/local/share/fonts/ledge
    cp -f "$home/.local/share/fonts/ledge/"* /usr/local/share/fonts/ledge/
    fc-cache -f /usr/local/share/fonts/ledge >/dev/null
fi

# State: owned by the user so the running shell can keep palette + wallpaper in sync;
# state/ (last user and session) belongs to the greeter.
mkdir -p "$state/state"
snapshot "$home" "$state"
chown "$user:$user" "$state" "$state/colors.json" "$state/wallpaper" 2>/dev/null || true
chmod 755 "$state"
chmod 644 "$state/colors.json" "$state/wallpaper" 2>/dev/null || true
chown greeter:greeter "$state/state"

# Avatar: ~/.face as the AccountsService icon (GDM reads the same file).
if [ -f "$home/.face" ]; then
    mkdir -p /var/lib/AccountsService/icons
    install -m 644 "$home/.face" "/var/lib/AccountsService/icons/$user"
fi

mkdir -p /etc/greetd
[ -f /etc/greetd/config.toml ] && ! grep -q ledge-greeter /etc/greetd/config.toml \
    && cp /etc/greetd/config.toml /etc/greetd/config.toml.pre-ledge.bak
cat > /etc/greetd/config.toml <<TOML
[terminal]
vt = 1

[default_session]
# ledge-greeter: minimal Hyprland (tap-to-click works) running the Quickshell greeter.
# Ctrl+Alt+F3 is the rescue console. Old cage setup: command = "cage -s -m last -- qs -p $share/shell.qml"
# Output goes to /dev/null: otherwise Hyprland's startup banner stays on the VT and
# flashes between the greeter exiting and the next session drawing.
command = "start-hyprland -- -c $share/hyprland.lua >/dev/null 2>&1"
user = "greeter"
TOML

if systemctl is-enabled --quiet greetd.service; then
    echo "Installed. greetd is the login manager: sudo systemctl restart greetd to load it now."
else
    echo "Installed. GDM is still the login manager."
    echo "Next: sudo $0 enable   (then reboot)"
fi
