# FullBleed launch film

The site plays the complete 77-second film. Each appearance has 69 native captures, its own animation and a Finder comparison. Both editions share the approved soundtrack and captions. Three.js renders 1920 × 1080 at 60 fps. FFmpeg produces 30 fps H.264/AAC site copies with fast-start indexes.

## Capture and render

Use macOS, Node.js, Chromium, ImageMagick and FFmpeg with libx264. Start at the project root. Run each capture with macOS in the corresponding appearance so the window chrome matches. Restore your usual appearance afterward. Set `CHROMIUM` to an installed Chromium executable or run `npx playwright install chromium` in `launch` after installing dependencies.

```sh
make download
npm ci --prefix launch
sh launch/capture.sh light
sh launch/capture.sh dark
npm test --prefix launch
sh launch/mix.sh
sh launch/mix.sh --ending
for mode in light dark; do
  FILM_THEME=$mode node launch/render.mjs --review
  sh launch/web.sh "$mode"
  node launch/check-cut.mjs ".build/launch/web-$mode.mp4"
done
```

The capture runs collect 30 editor frames, 30 language picker frames, six diagram and tab frames, and three stages of a release checklist. The last run connects the bundled CLI and MCP server to a disposable socket. It verifies that both edits reach the draft and the file on disk stays unchanged. Command names and arguments in the film are abbreviated for readability.

Sound provided the local WAV originals. Keep `impact69.wav`, `foley.wav`, `keyboard.wav` and `bleep.wav` in `.build/launch/`. The score plays continuously at native speed. `timing.mjs` pairs animation times with measured attacks in the recording. `film.mjs` maps playback time to the animation, while `mix.mjs` uses the inverse mapping to place the keys, clicks and splashes. To change a cut, move its soundtrack time in `cuts` and run `npm test` in `launch` before rendering. A checkout without the originals uses the matching site's 77-second video as an audio source. The fallback retains the finished mix and cannot retime individual cues.

## Check the ending and publish locally

`review.mjs` measures the stapled release app, counting the CLI symlink once. It defaults to `.build/release/0.1.0-5/FullBleed.app`. Set `FILM_APP` to the absolute path of the new signed, stapled app for later releases. The size card uses two decimal places and Finder shows one. When the rounded size changes, refresh both Finder captures before updating the guard in `review.mjs`. Use an isolated Finder list view with image previews off, a 28.4 MB JPEG named `Headshot.jpg` and the new app. Save the 2× window captures as `launch/finder-sizes.png` and `launch/finder-sizes-light.png`. The shot crops out the date column. Check the red circle against the size in both editions.

For a size-only update with the original 60 fps masters, demo captures and mixes still in `.build/launch`, run `sh launch/refresh-size.sh dark && sh launch/refresh-size.sh light`. This replaces the last eight seconds of each web edit, copies the existing site's AAC track, checks its hash and validates each cut. Run the two renders sequentially because they share an intermediate video.

Review the masters (`FullBleed-review-light.mp4` and `FullBleed-review-dark.mp4`) and both `contact-*.jpg` sheets in `.build/launch`. The cut checker measures discrete transitions against the approved mix. Inspect the camera dive and size teaser visually.

```sh
cp .build/launch/web-dark.mp4 site/assets/launch.mp4
cp .build/launch/web-light.mp4 site/assets/launch-film-light.mp4
CHECK_URL=http://127.0.0.1:8397/ node launch/check-site.mjs
```

For the last command, serve `site` over HTTP at the specified address. The check uses Chrome at four widths and exercises theme changes during playback and while paused, captions, dismissal and reopening.

## Revise

* `film.mjs` controls the master timeline, the opening and closing shots, and typography. The optional ending receives its size from `render.mjs`.
* `product.mjs` sequences native states from `tests/launch.m`. The camera moves between points in AppKit coordinates measured from the upper left, accounting for the 2× scale of the captures. The cursor, theme pills and table entry animation are editorial overlays. The keyboard mix and individual search results share the edit points in `timing.mjs`. The UI and each displayed code sample come from the app.
* `studio.mjs` builds the metal nib, rippling ink, and tiny beads. `objects.mjs` builds the main drop and sheet stack. The fonts come from the site's Atlas family.
* `render.mjs` serves project media over localhost for the duration of the export. It accepts `WIDTH` and `FPS` environment variables. Use a width divisible by 32 for an even 16∶9 frame. To review individual frames from the launch directory, run `WIDTH=960 node render.mjs 2.5 8.3 11 16.2 22.7 28 34.6 37.4 41.6 44.5 49.8 52.3 57.5 62.8 65.5`.

The separate homepage hover loops are built with `node launch/banner.mjs` from the project root. That script requires the launch node modules, Chromium, ImageMagick, and FFmpeg. It renders the light and dark banner treatments independently of the movie.
