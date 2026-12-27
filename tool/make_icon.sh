#!/bin/bash
set -e
mkdir -p assets/icon
IM=$(command -v magick || command -v convert || true)
if [ -z "$IM" ]; then exit 0; fi

# Основная иконка SentinelRoot (Calm Fintech Minimalism: Obsidian #09090B + Mint #39E5A5 + Gold #F5C84C)
$IM -size 1024x1024 xc:"#09090B" \
  -fill "#141418" -draw "roundrectangle 96,96 928,928 220,220" \
  -fill "#1E1E24" -draw "circle 512,512 512,188" \
  -fill none -stroke "#39E5A5" -strokewidth 54 -draw "circle 512,512 512,240" \
  -fill "#F5C84C" -stroke none -draw "circle 512,512 512,418" \
  /tmp/sentinel_icon.png

# Реалистичная светлая иконка прикрытия «Календарь» (Warm Editorial Cream + Emerald)
$IM -size 1024x1024 xc:"#F4F1EA" \
  -fill "#FFFFFF" -stroke "#DDD7C9" -strokewidth 14 -draw "roundrectangle 136,168 888,888 140,140" \
  -fill "#0A6B4A" -stroke none -draw "roundrectangle 136,168 888,368 140,140" \
  -fill "#0A6B4A" -draw "rectangle 136,276 888,368" \
  -fill "#FFFFFF" -draw "circle 330,268 330,236" \
  -fill "#FFFFFF" -draw "circle 694,268 694,236" \
  -fill "#111113" -gravity center -pointsize 290 -annotate +0+112 "15" \
  /tmp/calendar_icon.png

# Реалистичная иконка прикрытия «Калькулятор» (Obsidian + Gold '=' button)
$IM -size 1024x1024 xc:"#141418" \
  -fill "#1E1E24" -stroke none -draw "roundrectangle 128,128 896,896 180,180" \
  -fill "#09090B" -draw "roundrectangle 210,208 814,398 56,56" \
  -fill "#2C2C36" -draw "roundrectangle 210,456 384,630 48,48" \
  -fill "#2C2C36" -draw "roundrectangle 425,456 599,630 48,48" \
  -fill "#2C2C36" -draw "roundrectangle 640,456 814,630 48,48" \
  -fill "#2C2C36" -draw "roundrectangle 210,664 384,820 48,48" \
  -fill "#2C2C36" -draw "roundrectangle 425,664 599,820 48,48" \
  -fill "#F5C84C" -draw "roundrectangle 640,664 814,820 48,48" \
  /tmp/calculator_icon.png

cp /tmp/sentinel_icon.png assets/icon/logo.png
RES=android/app/src/main/res
for p in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  d="$RES/mipmap-${p%%:*}"
  s="${p##*:}"
  mkdir -p "$d"
  $IM /tmp/sentinel_icon.png -resize "${s}x${s}" "$d/ic_launcher.png"
  $IM /tmp/calendar_icon.png -resize "${s}x${s}" "$d/ic_calendar.png"
  $IM /tmp/calculator_icon.png -resize "${s}x${s}" "$d/ic_calculator.png"
done
