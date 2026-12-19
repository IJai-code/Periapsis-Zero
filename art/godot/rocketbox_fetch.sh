#!/bin/sh
# Fetch the Rocketbox avatars art/godot/rocketbox_people.py builds from
# (MIT, github.com/microsoft/Microsoft-Rocketbox) into art/sources/rocketbox:
# each one's face-shape FBX and the textures it uses (not the specular).
#     sh art/godot/rocketbox_fetch.sh Business_Female_01 Male_Adult_12 ...
set -e
OUT=art/sources/rocketbox
RAW=https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/master/Assets/Avatars
mkdir -p "$OUT"
[ -f "$OUT/LICENSE.md" ] || curl -sf -m 60 -o "$OUT/LICENSE.md" https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/master/LICENSE.md
for a in "$@"; do
  case $a in
    *_Adult_*|Female_Party_*) g=Adults ;;
    *_Child_*) g=Children ;;
    *) g=Professions ;;
  esac
  d="$OUT/$a"
  mkdir -p "$d/Textures"
  [ -s "$d/${a}_facial.fbx" ] || curl -sf -m 300 -o "$d/${a}_facial.fbx" "$RAW/$g/$a/Export/${a}_facial.fbx"
  # The textures it has (their stem, f014 or m005, and some have variants:
  # body_color_blue), from the repository's listing.
  names=$(curl -sf -m 60 "https://api.github.com/repos/microsoft/Microsoft-Rocketbox/contents/Assets/Avatars/$g/$a/Textures" \
    | grep -o '"name": *"[^"]*\.tga"' | sed 's/.*"\([^"]*\)"$/\1/')
  stem=$(echo "$names" | grep '_head_color' | head -1 | sed 's/_head_color.*//')
  for t in body_color body_normal head_color head_normal opacity_color; do
    f=$(echo "$names" | grep "^${stem}_$t" | head -1)
    [ -n "$f" ] || continue
    [ -s "$d/Textures/$f" ] || curl -sf -m 300 -o "$d/Textures/$f" "$RAW/$g/$a/Textures/$f"
  done
  echo "$a ($stem): $(du -sh "$d" | cut -f1)"
done
