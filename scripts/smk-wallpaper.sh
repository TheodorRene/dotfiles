#!/usr/bin/env bash
# Random public-domain painting from SMK (Statens Museum for Kunst) as the
# wallpaper and lock screen. Uses SMK's open REST API (no key); only picks
# public_domain:true works, which SMK marks as Public Domain Mark 1.0.
#
#   smk-wallpaper.sh [next]   fetch a new painting and make it the wallpaper
#   smk-wallpaper.sh login    `restore` if today's is set, else a silent `next`
#   smk-wallpaper.sh fetch    only download one; print its path
#   smk-wallpaper.sh current  print the current wallpaper's file (for swaylock)
#   smk-wallpaper.sh info     the current painting's story, as JSON
#   smk-wallpaper.sh caption  title / artist (dates), Pango markup (hyprlock)
#   smk-wallpaper.sh restore  show the current wallpaper again (every sway reload)
#
# Images land in ~/wallpapers/smk/. The current one is remembered in
# ~/.local/state/wallpaper/ (a symlink plus the SMK record), so it survives a
# reboot and swaylock shows the same picture. sway runs `restore` on every
# reload and `login` once per login, which fetches a new painting only on the
# first login of a day (current.json's mtime says when the painting was set);
# $mod+c runs `next` at any time, and that counts as today's painting. The
# `wallpaper` Claude skill uses `info`.
set -euo pipefail

dir=~/wallpapers/smk
state=${XDG_STATE_HOME:-$HOME/.local/state}/wallpaper
fallback=~/wallpapers/macos
width=3840   # IIIF scales server-side; 3840 covers the 4K monitor
art='https://api.smk.dk/api/v1/art'
search="$art/search/?keys=*&rows=1&fields=object_number,image_iiif_id"
filters='&filters=[has_image:true],[public_domain:true],[image_hq:true],[object_names:maleri],[image_orientation:landscape]'

quiet=
# Nothing has been shown or changed when this runs, so the current painting
# stays up. At login ($quiet) it only logs: no network is normal there.
fail() {
  [[ -n $quiet ]] || notify-send -u critical "SMK wallpaper" "$1"
  echo "smk-wallpaper: $1" >&2
  exit 1
}

# The current wallpaper file; never empty, because swaylock -i needs a path.
current_path() {
  local f
  if f=$(readlink -e "$state/current") && [[ -s $f ]]; then echo "$f"; else echo "$fallback"; fi
}

# Start swaybg on $1, then kill the previous ones, so there's no grey flash.
# 9>&-: don't let swaybg inherit the lock fd, or it holds the lock forever.
show() {
  local old
  old=$(pgrep -x swaybg || true)
  swaybg -i "$1" -m fill >/dev/null 2>&1 9>&- &
  disown
  sleep 0.5
  [[ -n $old ]] && kill $old 2>/dev/null || true
}

info() {
  local img
  img=$(current_path)
  if [[ ! -s $state/current.json || $img == "$fallback" ]]; then
    echo "The current wallpaper ($img) is not an SMK artwork." >&2
    exit 1
  fi
  # The fields that carry the story; the full record is in current.json.
  jq --arg img "$img" '{
      object_number,
      titles: [.titles[]? | "\(.title) (\(.language // "?"))"],
      artist,
      creators: [.production[]? | {creator, nationality: .creator_nationality,
                 born: .creator_date_of_birth[0:4], died: .creator_date_of_death[0:4],
                 history: .creator_history}],
      date: .production_date[0].period,
      techniques, materials,
      dimensions: [.dimensions[]? | "\(.type) \(.value) \(.unit)"],
      labels: [.labels[]? | {text, year: .date[0:4]}],
      content_description, content_subject, literary_reference,
      object_history_note, inscriptions, production_dates_notes,
      exhibitions: [.exhibitions[]? | "\(.exhibition), \(.venue) \(.date_start[0:4])"],
      acquired: .acquisition_date[0:4],
      on_display, room: .current_location_name,
      url: .frontend_url, rights,
      record: "'"$state"'/current.json", image: $img
    } | with_entries(select(.value != null and .value != []))' "$state/current.json"
}

next() {
  # One run at a time: a second key press while downloading is ignored.
  exec 9>"${XDG_RUNTIME_DIR:-/tmp}/smk-wallpaper.lock"
  flock -n 9 || exit 0

  mkdir -p "$dir" "$state"

  # curl -g: the filter syntax uses [...], which curl would otherwise glob.
  local found item id iiif file record
  found=$(curl -sgf --max-time 20 "$search$filters" | jq -r '.found') || fail "SMK API unreachable"
  [[ $found =~ ^[0-9]+$ && $found -gt 0 ]] || fail "SMK search returned no works"

  item=$(curl -sgf --max-time 20 "$search$filters&offset=$(( (RANDOM * 32768 + RANDOM) % found ))" \
    | jq -c '.items[0]') || fail "SMK API unreachable"
  id=$(jq -r '.object_number' <<<"$item")
  iiif=$(jq -r '.image_iiif_id // empty' <<<"$item")
  [[ -n $iiif ]] || fail "$id has no IIIF image"

  file="$dir/$id.jpg"
  if [[ ! -s $file ]]; then
    curl -sgf --max-time 120 -o "$file.part" "$iiif/full/$width,/0/default.jpg" \
      || { rm -f "$file.part"; fail "download of $id failed"; }
    mv "$file.part" "$file"
  fi

  if [[ ${1:-} == fetch ]]; then
    echo "$file"
    return
  fi

  # Full record for `info`. The image is already here, so don't fail on this.
  record=$(curl -sgf --max-time 20 "$art/?object_number=$id" | jq -c '.items[0]') || record=null
  [[ $record == null ]] && record=$item
  printf '%s\n' "$record" >"$state/current.json.part"
  mv "$state/current.json.part" "$state/current.json"
  ln -sfn "$file" "$state/current"

  show "$file"
  notify-send "Wallpaper" "$(jq -r '"\(.titles[0].title // "Untitled")\n\(.artist[0] // "Unknown") (\(.production_date[0].period // "?")) · SMK \(.object_number)"' <<<"$record")"
}

# Two lines for the lock screen (hypr/hyprlock.conf): the title in italics, then
# artist and dates. Pango markup, so escape &<>. Prints nothing when the
# wallpaper isn't an SMK painting, so the label stays empty.
caption() {
  [[ $(current_path) != "$fallback" && -s $state/current.json ]] || return 0
  jq -r 'def esc: gsub("&"; "&amp;") | gsub("<"; "&lt;") | gsub(">"; "&gt;");
    "<i>\(.titles[0].title // "Untitled" | esc)</i>\n\(.artist[0] // "Unknown" | esc) (\(.production_date[0].period // "?"))"' \
    "$state/current.json"
}

case ${1:-next} in
  next)    next ;;
  login)   quiet=1
           # One painting a day: if today's is already set (by login or
           # $mod+c; next writes current.json), just show it, no network.
           if [[ $(current_path) != "$fallback" && -s $state/current.json
                 && $(date -r "$state/current.json" +%F) == "$(date +%F)" ]]; then
             show "$(current_path)"
             exit 0
           fi
           # Wifi may still be connecting at login; wait up to 60 s for the API
           # itself. nm-online returns too early (the Docker bridge counts as
           # connected). Still offline after that, next fails quietly.
           for _ in {1..20}; do
             curl -sgf -o /dev/null --max-time 5 "$search$filters" && break
             sleep 3
           done
           next ;;
  fetch)   next fetch ;;
  current) current_path ;;
  info)    info ;;
  caption) caption ;;
  restore) show "$(current_path)" ;;
  *)       sed -n '6,12p' "$0" | sed 's/^# *//' >&2; exit 2 ;;
esac
