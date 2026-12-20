# Exercise animations

One animation per exercise, named after the exercise's `id`, e.g.
`barbell_bench_press.webp`.

Either `.webp` or `.gif` works. Seed data declares `.gif`, but the extension is
resolved at load (see `previewCandidates` in
`lib/shared/utils/exercise_preview.dart`), so the format can change without
touching the seed entries. WebP wins when both are present.

An exercise with no file shows a "Preview coming soon" placeholder, so a
partial folder is a working state.

## What ships today

301 animated WebPs, 360×360, ~60 KB each, **about 18 MB in total**: one for
every built-in exercise. They come from
[ExerciseGymGifsDB](https://github.com/JahelCuadrado/ExerciseGymGifsDB) and are
fetched by `tool/sync_exercise_db.dart`, which also generates the exercise list
and holds the provenance note. Credited on the Help screen.

Upstream publishes each loop as a 360px GIF of about 300 KB, and as a 128px
thumbnail. The thumbnails used to ship, for all ~1,270 upstream exercises, and
looked soft on the detail screen, which draws the preview most of a screen
wide. Now the library is an allow-list of about 300
(`tool/exercise_library_keep.dart`), and the tool converts each GIF to a lossy
WebP at quality 50, a fifth of the GIF's size. A local-first app has no server
to stream from, so every byte here is paid by every user at install time.

## Refreshing

```bash
dart run tool/sync_exercise_db.dart --gif2webp=<path to gif2webp>
```

Regenerates `lib/features/exercises/data/exercise_catalog_data.dart` and
downloads any missing or smaller-than-360px preview. `gif2webp` is part of
Google's libwebp tools (https://developers.google.com/speed/webp/download);
the flag can be left out when it is on the PATH. `--force` downloads
everything again; `--no-media` only regenerates the list; `--list-all` prints
every id that could be added to the allow-list. Previews whose exercise no
longer exists are deleted.

`dart run tool/check_exercise_gifs.dart` reports coverage, total size, and any
file whose name matches no exercise. That last case is the one worth catching:
a misnamed file looks present on disk but never shows up in the app.
`test/exercise_preview_test.dart` enforces the same rules and a 30 MB budget.

## Older hardware

Every visible animation decodes continuously. One at a time on the detail
screen is fine, but a scrolling list of them is not, so the lists show only
each preview's first frame, decoded at the size it's drawn.
