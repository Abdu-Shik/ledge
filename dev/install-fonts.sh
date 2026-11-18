#!/usr/bin/env bash
# Install the fonts the shell uses into ~/.local/share/fonts/ledge (no root needed).
# Inter = UI text, Space Grotesk = numbers and headings. Icons use Material Symbols Rounded and
# the clipboard rows use JetBrainsMono Nerd Font; install those from your distro
# (Arch: ttf-material-symbols-variable, ttf-jetbrains-mono-nerd).
set -euo pipefail

dir="$HOME/.local/share/fonts/ledge"
base="https://raw.githubusercontent.com/google/fonts/main/ofl"
mkdir -p "$dir"
curl -fsSL "$base/inter/Inter%5Bopsz,wght%5D.ttf" -o "$dir/Inter-Variable.ttf"
curl -fsSL "$base/spacegrotesk/SpaceGrotesk%5Bwght%5D.ttf" -o "$dir/SpaceGrotesk-Variable.ttf"
fc-cache -f "$dir"
fc-match Inter
fc-match "Space Grotesk"
