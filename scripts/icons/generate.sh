#!/usr/bin/env bash
#
# Generates the placeholder app icon: a flat colour with the app's initial. It exists so archives
# pass App Store validation; replace it with real artwork before shipping.
#
# Usage: bash scripts/icons/generate.sh [initial] [colour]
#   initial  letter on the icon (default: first letter of APP_NAME in Shared.xcconfig)
#   colour   background colour as #RRGGBB (default: #3D6CF5)
#
# Needs rsvg-convert (macOS: brew install librsvg; Linux: apt-get install librsvg2-bin) and python3.
#
# Writes App/Assets.xcassets/AppIcon.appiconset (light, dark and tinted, 1024 pt).

set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

script_dir=scripts/icons
app_dir=ios/Spectra
shared="$app_dir/Configurations/Shared.xcconfig"

setting() {
  sed -n "s/^$1 = //p" "$shared" | head -n 1
}

initial="${1:-$(setting APP_NAME | cut -c1)}"
colour="${2:-#3D6CF5}"

if [[ ! "$initial" =~ ^[A-Za-z0-9]$ ]]; then
  echo "initial must be a single letter or digit: '$initial'" >&2
  exit 1
fi
if [[ ! "$colour" =~ ^#[0-9A-Fa-f]{6}$ ]]; then
  echo "colour must look like #RRGGBB: '$colour'" >&2
  exit 1
fi
if ! command -v rsvg-convert >/dev/null 2>&1; then
  echo "rsvg-convert missing. macOS: brew install librsvg; Linux: apt-get install librsvg2-bin" >&2
  exit 1
fi

initial=$(printf '%s' "$initial" | tr '[:lower:]' '[:upper:]')
font="font-family=\"SF Pro Rounded, Helvetica Neue, Helvetica, Arial, DejaVu Sans, sans-serif\" font-weight=\"bold\""

# Prints an SVG of the given appearance at width x height.
#   full    background + disc + initial
#   dark    dark appearance: dark background, coloured disc and initial
#   tinted  tinted appearance: greyscale on black; the system applies the tint
svg() {
  local layer="$1" width="$2" height="$3"
  local short=$((width < height ? width : height))
  local cx=$((width / 2)) cy=$((height / 2))
  local radius=$((short * 34 / 100)) size=$((short * 46 / 100))
  # Cap height is about 0.7 em, so shifting the baseline by 0.35 em centres the letter.
  local baseline=$((cy + size * 35 / 100))

  local background="<rect width=\"$width\" height=\"$height\" fill=\"$colour\"/>"
  background+="<rect width=\"$width\" height=\"$height\" fill=\"url(#shade)\"/>"
  local disc="<circle cx=\"$cx\" cy=\"$cy\" r=\"$radius\" fill=\"#FFFFFF\" fill-opacity=\"0.22\"/>"
  local letter="<text x=\"$cx\" y=\"$baseline\" font-size=\"$size\" $font text-anchor=\"middle\" fill=\"#FFFFFF\">$initial</text>"

  local body
  case "$layer" in
    full) body="$background$disc$letter" ;;
    dark)
      body="<rect width=\"$width\" height=\"$height\" fill=\"#1C1C1E\"/>"
      body+="<circle cx=\"$cx\" cy=\"$cy\" r=\"$radius\" fill=\"$colour\" fill-opacity=\"0.35\"/>"
      body+="${letter//fill=\"#FFFFFF\"/fill=\"$colour\"}"
      ;;
    tinted)
      body="<rect width=\"$width\" height=\"$height\" fill=\"#000000\"/>"
      body+="<circle cx=\"$cx\" cy=\"$cy\" r=\"$radius\" fill=\"#FFFFFF\" fill-opacity=\"0.25\"/>$letter"
      ;;
    *)
      echo "unknown layer $layer" >&2
      exit 1
      ;;
  esac

  cat <<EOF
<svg xmlns="http://www.w3.org/2000/svg" width="$width" height="$height" viewBox="0 0 $width $height">
<defs><linearGradient id="shade" x1="0" y1="0" x2="0" y2="1">
<stop offset="0" stop-color="#FFFFFF" stop-opacity="0.12"/><stop offset="1" stop-color="#000000" stop-opacity="0.12"/>
</linearGradient></defs>
$body
</svg>
EOF
}

opaque=()

# render <layer> <width> <height> <output.png>
render() {
  mkdir -p "$(dirname "$4")"
  svg "$1" "$2" "$3" | rsvg-convert --width "$2" --height "$3" --format png --output "$4"
  opaque+=("$4")
}

# json <path> <content>: writes an asset catalog Contents.json.
json() {
  mkdir -p "$(dirname "$1")"
  printf '%s\n' "$2" >"$1"
}
info='"info" : { "author" : "xcode", "version" : 1 }'

# Single size; Xcode generates the rest.
ios="$app_dir/App/Assets.xcassets/AppIcon.appiconset"
rm -rf "$ios"
render full 1024 1024 "$ios/AppIcon.png"
render dark 1024 1024 "$ios/AppIcon-Dark.png"
render tinted 1024 1024 "$ios/AppIcon-Tinted.png"
json "$ios/Contents.json" '{
  "images" : [
    { "filename" : "AppIcon.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" },
    {
      "appearances" : [ { "appearance" : "luminosity", "value" : "dark" } ],
      "filename" : "AppIcon-Dark.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024"
    },
    {
      "appearances" : [ { "appearance" : "luminosity", "value" : "tinted" } ],
      "filename" : "AppIcon-Tinted.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024"
    }
  ],
  '"$info"'
}'

python3 "$script_dir/flatten_png.py" "${opaque[@]}"
echo "Generated placeholder icons with '$initial' on $colour."
