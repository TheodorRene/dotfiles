# Spotify takes ~8 seconds to start on the first launch of the day

**Status: Nothing applied.** Measured 2026-11-29 on the snap `spotify`
1.2.95.453 (rev 99), kernel `7.0.0-1017-oem`. The options are written down for
later; the user chose to wait.

## Symptom

Launching Spotify sometimes takes ~5 s before the window even appears and ~8 s
before it is usable. Other times it's up in about 2 s. The slow case is a
**cold start**: the first launch after boot, or after memory pressure has
pushed Spotify's files out of the page cache (RAM the kernel uses to cache
files read from disk). On this machine that happens regularly; see
*Memory / OOM* in `agents.md`.

## Measurements

All times are from launch. Two cold runs, three warm runs, identical to within
0.1 s. For the cold runs the page cache was dropped first with
`sync; echo 3 | sudo tee /proc/sys/vm/drop_caches`.

| Run | Window appears | UI usable | Artwork loaded |
|---|---|---|---|
| Snap, cold (2 runs) | 5.15–5.2 s | ~7.6 s | ~9 s |
| Snap, warm (3 runs) | 0.46–0.5 s | 1.9–2.1 s | ~3 s |
| Snap's own files copied to ext4, cold | **0.62 s** | not comparable | – |
| Snap's own files copied to ext4, warm | 0.31 s | not comparable | – |

- **"Window appears"** is sway's `new` window event.
- **"UI usable"** is read off screenshots of the window taken every 0.25 s.
  Warm: blank at 0.5 s, sidebar and player bar at 1.2 s, home page at 1.9 s.
  The window title is **not** a usable signal: Spotify sets
  `Spotify Premium` at the moment the window maps, before anything is drawn.
- **The ext4 rows** ran `/snap/spotify/99/usr/share/spotify` copied to
  `~/.cache/spotify-starttest` (ext4; `/tmp` is tmpfs, so it would have been
  RAM). It ran outside the snap, with a throwaway `HOME`, so it showed the
  login screen. That's why only the window time compares. The host libraries
  satisfy every dependency (`ldd` reports nothing missing). The copy was
  deleted afterwards.

Per-process start times show where the cold time goes. Every stage is ~10x
slower cold:

| Process started at | Cold | Warm |
|---|---|---|
| crashpad (first child) | 1.88 s | 0.13 s |
| zygotes | 2.02 s | 0.16 s |
| GPU process | 3.52 s | 0.35 s |
| renderer | 4.92 s | 0.42 s |
| window maps | 5.20 s | 0.50 s |

Cold, the processes also used ~9 s more CPU than warm. The browser process
alone used 9.7 s against 3.1 s, the renderer 8.2 s against 6.4 s, the GPU
process 2.2 s against 1.4 s.

## Cause

**Verified: reading Spotify through the snap's squashfs image costs ~4.5 s of
every cold start.** The same binary on ext4 opens its window in 0.62 s cold
against 5.15 s for the snap. A start reads about **325 MB**; `libcef.so` alone
is 250 MB:

```
$ ls -la /snap/spotify/99/usr/share/spotify/ | sort -k5 -n | tail -2
-r-xr-xr-x 1 root root  59769496 Aug  5 04:53 spotify
-rw-rw-r-- 1 root root 249576072 Aug  5 04:53 libcef.so
```

(325 MB is the ext4 copy's page-cache residency after its cold run: 325 of
370 MB.)

**Theorised: it's decompression on one thread.** The image is mounted with
`threads=single`:

```
/var/lib/snapd/snaps/spotify_99.snap on /snap/spotify/99 type squashfs (ro,nodev,relatime,errors=continue,threads=single,...)
```

The extra ~9 s of CPU on a cold start fits decompression being charged to the
processes that fault the pages in. The compression type wasn't checked: the
`.snap` file is root-only. A 151 MB snap holding 370 MB suggests xz, which is
snapcraft's default.

### Ruled out (measured)

| Suspect | Finding |
|---|---|
| Snap confinement | `snap run --shell spotify -c true` takes 0.10 s, and 0.13 s with the `gpu-2404-wrapper` + `desktop-launch` command chain. |
| XWayland | Already native: sway shows `"shell":"xdg_shell"`. The desktop override `applications/spotify_spotify.desktop` (2026-10-23) passes `--ozone-platform=wayland`. |
| Software rendering | The GPU process maps the snap's Mesa 25.2 (`mesa-2404`). Its DRM fdinfo shows `drm-driver: xe` with nonzero `drm-cycles-rcs`, so the Intel GPU is in use. |
| The 22 GB cache | `~/snap/spotify/common/.cache/spotify`: `Data/` 20 GB (878 streamed-audio files, no offline downloads), `Browser/` 1.2 GB, `Users/*/primary.ldb` 476 MB. Warm starts are 2 s with all of it in place. **Not tested:** a start with the cache removed. |
| Network / login | The home page renders at 1.9 s warm. Artwork fills in over the next ~1 s, which is the only part that waits on the network. |
| AppArmor denials at launch | Three, all D-Bus (Secret Service `ReadAlias`, a system-bus `GetManagedObjects`, a UPower signal). A denial returns immediately, so none can stall startup. |

## Options (nothing applied)

Ranked by gain for effort.

### 1. Install the deb or the Flatpak instead of the snap

**Expected gain:** cold start ~5.2 → ~0.6 s to the window. The window figure is
measured with the ext4 copy. The usable time should go from ~7.6 s to roughly
3 s, but that figure is theorised. Warm starts gain ~0.2 s.

- **Deb (Spotify's own apt repo):** closest to what was measured. Needs sudo,
  and the repo's signing key has changed several times, which breaks
  `apt update` until the key is replaced. Follow the current instructions on
  Spotify's Linux download page rather than a key URL copied from here. The
  binary is `/usr/bin/spotify`. Data goes to `~/.config/spotify` and
  `~/.cache/spotify`. Not confined.
- **Flatpak (`com.spotify.Client` on Flathub):** maintained by the community,
  not Spotify. It's a wrapper that downloads Spotify's deb at install time.
  **No sudo**: flathub is already a `--user` remote here.
  `flatpak install --user flathub com.spotify.Client`. It needs the
  `org.freedesktop.Platform//25.08` runtime. Its files are plain on ext4, so it
  should land close to the deb, but **this isn't measured**. Data goes to
  `~/.var/app/com.spotify.Client`.

What switching involves:

- Log in again. The streaming cache starts empty.
- **The desktop override must change.** Today it shadows
  `spotify_spotify.desktop` with `Exec=env -u DISPLAY /snap/bin/spotify
  --ozone-platform=wayland %U`. The deb's entry is `spotify.desktop`; the
  Flatpak's is `com.spotify.Client.desktop`. The new override needs the same
  basename, the new `Exec`, and still `--ozone-platform=wayland`, because
  Spotify is CEF and `ELECTRON_OZONE_PLATFORM_HINT` doesn't reach it. Update
  the `symlinkifier.pl` line too.
- `waybar/config` runs `playerctl -p spotify`. The MPRIS name should stay
  `spotify` for both, but that's **not checked**.
- **Gotcha when removing the snap:** a plain `snap remove` takes an automatic
  snapshot of the snap's data into `/var/lib/snapd/snapshots`, which here is
  ~22 GB. Use `sudo snap remove --purge spotify` to drop it outright. Only do
  that once the new install works.
- Repeat the timing afterwards (see *How to measure*) to confirm the gain.

### 2. Keep the snap, preload its files at login

A user systemd oneshot at login reads the files Spotify maps (`libcef.so`, the
`spotify` binary, `*.pak`/`*.bin`, plus the `gnome-46-2404` and `mesa-2404`
libraries it loads) into the page cache. The first launch then behaves warm,
at ~2 s. It's cheap, needs no sudo and lives in this repo, but memory pressure
evicts the files again, so it only helps sometimes. It costs ~5 s of CPU and
~325 MB+ of reads at every login. Get the file list from a running instance:
`awk '{print $6}' /proc/<pid>/maps | sort -u` over all `pgrep -x spotify`
pids. **Not built.**

### 3. Autostart Spotify hidden at login

It would always appear instantly, but it holds ~1.3 GB of RSS all day (main
588 MB + renderer 510 MB + GPU 226 MB, measured). **Not recommended** on this
machine, given the OOM history.

### No gain available

- **Launch flags:** Wayland and GPU are already right. No flag was found that
  would help.
- **Pruning the cache:** no expected startup gain. It's only worth doing to
  get ~22 GB back on a disk that's 77% full (Spotify Settings → Storage).
  `latest/candidate` (1.3.8) exists; a newer client version wasn't tested and
  wouldn't change the squashfs cost.

## How to measure

The script below launches Spotify exactly as the desktop entry does. It
records each process's start time from `/proc/<pid>/stat` (10 ms resolution)
and sway's window events, then screenshots the window every ~0.25 s for 12 s.
Quit Spotify first: `dbus-send --session --dest=org.mpris.MediaPlayer2.spotify
--type=method_call /org/mpris/MediaPlayer2 org.mpris.MediaPlayer2.Quit`.
For a cold run, drop the page cache right before (sudo, see above). Read the
frames by eye with `magick montage`, or look for where the frame-to-frame
difference settles.

Set `SPOTIFY_CMD` to time a different binary (e.g. `/usr/bin/spotify`, or
`flatpak run com.spotify.Client`). Set `SPOTIFY_ENV` to `VAR=value` pairs for
`env`. Results go to `./runs/<label>.*`, next to the script.

<details><summary><code>time-spotify.sh &lt;label&gt;</code></summary>

```bash
#!/usr/bin/env bash
set -u
label=$1; shift
out=$(dirname "$0")/runs; mkdir -p "$out"
pgrep -x spotify >/dev/null && { echo "Spotify is running; quit it first" >&2; exit 1; }
hz=$(getconf CLK_TCK)
up() { awk '{print $1}' /proc/uptime; }

swaymsg -t subscribe -m '["window"]' \
  | jq --unbuffered -r 'select(.container.app_id=="spotify") | "\(.change)\t\(.container.name)"' \
  | while IFS= read -r l; do printf '%s\t%s\n' "$(up)" "$l"; done > "$out/$label.sway" &
sub=$!; sleep 0.3

t0=$(up)
setsid -f env -u DISPLAY ${SPOTIFY_ENV:-} ${SPOTIFY_CMD:-/snap/bin/spotify} --ozone-platform=wayland "$@" >"$out/$label.stdout" 2>&1

for _ in $(seq 900); do grep -q $'\tnew\t' "$out/$label.sway" 2>/dev/null && break; sleep 0.1; done
shots=$out/$label.shots; rm -rf "$shots"; mkdir -p "$shots"
end=$(awk -v t=$(up) 'BEGIN{print t+12}')
while awk -v n=$(up) -v e=$end 'BEGIN{exit !(n<e)}'; do
  g=$(swaymsg -t get_tree | jq -r '.. | objects | select(.app_id?=="spotify") | .rect | "\(.x),\(.y) \(.width)x\(.height)"' | head -1)
  t=$(up)
  [ -n "$g" ] && grim -g "$g" -t png -l 0 "$shots/$(awk -v t=$t -v t0=$t0 'BEGIN{printf "%06.2f", t-t0}').png" 2>/dev/null
  sleep 0.2
done
kill $sub 2>/dev/null; pkill -f "swaymsg -t subscribe -m" -P $$ 2>/dev/null

{
  echo "# $label  (t=0 at launch; seconds)"
  for p in $(pgrep -x spotify); do
    st=$(awk '{print $22}' /proc/$p/stat)
    cpu=$(awk -v hz=$hz '{printf "%.1f", ($14+$15)/hz}' /proc/$p/stat)
    typ=$(tr '\0' ' ' < /proc/$p/cmdline | grep -oE -- '--(type|utility-sub-type)=[^ ]+' | tail -1)
    awk -v st=$st -v hz=$hz -v t0=$t0 -v c=$cpu -v ty="${typ:-browser}" \
      'BEGIN{printf "proc %6.2f  cpu %5ss  %s\n", st/hz - t0, c, ty}'
  done | sort -k2 -n
  awk -F'\t' -v t0=$t0 '{printf "sway %6.2f  %s  %s\n", $1 - t0, $2, $3}' "$out/$label.sway"
} | tee "$out/$label.log"
```

</details>

**Gotchas from the measuring:**

- `pkill -f <pattern>` run from a shell whose own command line contains the
  pattern kills that shell. Use `pkill -x spotify`.
- The CPU column adds user and system time together. Record them separately
  (`$14` and `$15`) to confirm the decompression theory.
- `fincore` isn't installed. Page-cache residency was read with a small
  `mincore(2)` script instead.

## Verified vs theorised

- **Verified:** the timings above. Snap overhead outside squashfs is 0.13 s.
  The same binary on ext4 starts ~4.5 s faster cold. The GPU is in use.
  Wayland is native.
- **Theorised:** that the squashfs cost is single-threaded decompression. The
  deb/Flatpak "usable" time of ~3 s. That the Flatpak matches the ext4 copy.
  That the cache doesn't affect startup (no run without it).

## Not tracked by this repo

Nothing was changed. The only related config tracked here is the existing
desktop override, `applications/spotify_spotify.desktop`.
