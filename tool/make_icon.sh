#!/bin/bash
set -e
mkdir -p assets/icon
IM=$(command -v magick || command -v convert || true)
if [ -z "$IM" ]; then exit 0; fi

# Основная иконка SentinelRoot (Obsidian Astral — щит + орбита + пульс)
$IM -size 1024x1024 xc:"#080B14" \
  -fill "#121A30" -draw "circle 512,512 512,96" \
  -stroke "#7C3AED" -strokewidth 18 -fill none -draw "circle 512,512 512,118" \
  -stroke "#38BDF8" -strokewidth 46 -fill none -draw "circle 512,512 512,175" \
  -stroke "#2DD4BF" -strokewidth 44 -fill none \
  -draw "stroke-linecap round stroke-linejoin round polyline 275,525 415,525 478,330 552,690 622,465 750,465" \
  /tmp/sentinel_icon.png

# Реалистичная светлая иконка прикрытия «Календарь» (ic_calendar)
$IM -size 1024x1024 xc:"#F8FAFC" \
  -fill "#FFFFFF" -stroke "#E2E8F0" -strokewidth 12 -draw "roundrectangle 140,170 884,884 110,110" \
  -fill "#2563EB" -stroke none -draw "roundrectangle 140,170 884,370 110,110" \
  -fill "#2563EB" -draw "rectangle 140,280 884,370" \
  -fill "#FFFFFF" -draw "circle 330,270 330,238" \
  -fill "#FFFFFF" -draw "circle 694,270 694,238" \
  -fill "#1E293B" -gravity center -pointsize 290 -annotate +0+115 "15" \
  /tmp/calendar_icon.png

cp /tmp/sentinel_icon.png assets/icon/logo.png
RES=android/app/src/main/res
for p in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  d="$RES/mipmap-${p%%:*}"
  s="${p##*:}"
  mkdir -p "$d"
  $IM /tmp/sentinel_icon.png -resize "${s}x${s}" "$d/ic_launcher.png"
  $IM /tmp/calendar_icon.png -resize "${s}x${s}" "$d/ic_calendar.png"
done
