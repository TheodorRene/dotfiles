---
name: wallpaper
description: The user's desktop wallpaper and lock screen, which show a random public-domain painting from SMK (Statens Museum for Kunst, Copenhagen). Use when the user says "next image", "next wallpaper", "new painting", "change my background", or asks about the current picture: "tell me about my wallpaper", "what's this painting", "who painted my background", "what's on my lock screen", "tell me the story of this image".
---

# Wallpaper

One script does everything: `~/dotfiles/scripts/smk-wallpaper.sh` (not on `PATH`).
The wallpaper and swaylock always show the same file, so "the current image", "my
background" and "my lock screen" all mean the same painting.

| User says | Run |
|---|---|
| "next image", "new wallpaper", "change it" | `~/dotfiles/scripts/smk-wallpaper.sh next` |
| "tell me about it", "what is this", "who painted it" | `~/dotfiles/scripts/smk-wallpaper.sh info` |
| (you need the file path) | `~/dotfiles/scripts/smk-wallpaper.sh current` |

- `next` changes the live background. The user asking for it is the go-ahead; don't
  ask again. It takes ~5-20 s (a 3840 px download) and shows a notification with
  the title. **After `next`, briefly say what came up** (title, artist, year) and
  offer the story; don't tell the whole story unasked.
- `$mod+c` runs the same `next`, so the painting may have changed since you last
  looked. Run `info` again rather than reusing an earlier answer.
- `info` exits 1 with "not an SMK artwork" when the wallpaper is the fallback
  `~/wallpapers/macos` (nothing picked yet, or the file was deleted). Say so and
  offer `next`.

## Telling the story

1. Run `info`. It prints the fields that matter, as JSON. The full SMK record is
   at the `record` path, if you need something it leaves out.
2. **Look at the painting**: Read the `image` path. The Read tool downscales it,
   which is fine. Describe what is actually there (composition, figures, light),
   and tie it to the text. Don't describe it from the title alone.
3. Tell it in this order, skipping what's missing:
   - What we're looking at, and the subject or myth (`titles`, `content_description`,
     `literary_reference`).
   - **`labels`**: SMK's own museum wall texts, often several from different
     exhibitions over the years. They're the best source; use them first.
   - The artist (`creators[].history` is SMK's biography, when present), and when
     and how it was made (`date`, `techniques`, `dimensions`).
   - How it reached the collection (`acquired`, `object_history_note`) and where
     it has been shown (`exhibitions`).
   - **If `on_display` is true, say which room (`room`) it hangs in at SMK in
     Copenhagen**: the user could go and see it. End with the `url` (SMK Open).
4. The record is **mostly Danish**. Translate it, and give the Danish title too.

**Separate SMK's record from your own knowledge.** Say "SMK's label says…" for
record content. Anything you add from general art history is yours, so say so, and
keep it modest. **Point out inconsistencies; don't smooth them over**: records
sometimes carry odd data (e.g. an artist whose recorded lifespan doesn't cover the
painting's date). Many works have no labels and little description. Then say the
record is thin rather than padding it out.

## How it works (for questions or fixes)

- Picks at random from SMK works that are public domain, high quality, landscape
  orientation, and paintings (~1,000 works). SMK marks them Public Domain Mark 1.0,
  so they're free to use. IIIF scales them to 3840 px wide on SMK's side.
- Images go to `~/wallpapers/smk/<object_number>.jpg`. The current choice is
  `~/.local/state/wallpaper/current` (a symlink) plus `current.json` (the record).
- **It changes at every login**: sway's `exec … login` (startup only, not on
  reload) runs `next` quietly. Meanwhile `exec_always … restore` shows the
  previous painting, so at login the old one appears first and is swapped for the
  new one a few seconds later, once downloaded. On a config reload only `restore`
  runs, so the painting stays.
- `login` waits up to 30 s for NetworkManager (`nm-online`), then tries once. If
  that fails (offline, SMK down), it only logs to stderr, with no notification,
  and the restored painting stays up. `next` on `$mod+c` still notifies on failure.
- swaylock (`$lock` in `sway/config`, and `scripts/swayidle-lock.sh`) calls
  `smk-wallpaper.sh current`, which **always prints an existing file** (falling
  back to `~/wallpapers/macos`). Keep it that way: an empty path would break
  `swaylock -i`.
- The SMK API is free, needs no key, and is documented at
  `https://api.smk.dk/api/v1/docs`. There is no official SMK MCP server, and none
  is needed.
