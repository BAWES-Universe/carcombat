#!/usr/bin/env bash
# Regenerate the game's artwork on Linux. Requires Bash, Inkscape, Fontconfig
# and ImageMagick. No dependency on these tools at build time or in-game.
set -euo pipefail
cd "$(dirname "$0")/../.."
art=tools/branding
dest=assets/branding
mkdir -p "$dest"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export HOME="$work" XDG_CACHE_HOME="$work/.cache" XDG_CONFIG_HOME="$work/.config"
mkdir -p "$XDG_CACHE_HOME" "$XDG_CONFIG_HOME"
ln -s "$PWD/assets/fonts" "$work/fonts"
cat > "$work/fonts.conf" <<EOF
<fontconfig><dir>$work/fonts</dir><cachedir>$work/fontcache</cachedir></fontconfig>
EOF
export FONTCONFIG_FILE="$work/fonts.conf"
test "$(fc-match -f '%{family}' 'Black Ops One')" = 'Black Ops One'
if command -v magick >/dev/null; then
    converter=magick
else
    converter=convert
fi
cp "$art/inferno.svg.in" "$work/main.svg"
sed 's/href="#car"/href="#small"/' "$work/main.svg" > "$work/small.svg"
for style in main small; do
    inkscape "$work/$style.svg" -o "$work/$style.png" --export-width=1024
done
layers=()
for size in 16 24 32 48 64 128 256; do
    style=main
    if ((size <= 24)); then style=small; fi
    "$converter" "$work/$style.png" -resize "${size}x${size}" -strip -depth 8 "PNG32:$work/$size.png"
    layers+=("$work/$size.png")
done
cp "$work/256.png" "$dest/icon.png"
"$converter" "${layers[@]}" -depth 8 -type TrueColorAlpha "$dest/junkyard_heat.ico"

# The boot poster uses the same vehicle paths as the desktop icon.
sed -n '/<defs>/,/<\/defs>/p' "$work/main.svg" > "$work/car-defs"
sed "/<!-- Vehicle definitions -->/r $work/car-defs" "$art/boot.svg.in" > "$work/boot.svg"
inkscape "$work/boot.svg" -o "$work/boot.png" --export-width=1920
"$converter" "$work/boot.png" -resize 960x540 -strip -depth 8 "PNG24:$dest/boot.png"
