# AGENTS.md -- Eat Prey Nap

For AI coding agents (https://agents.md). Read `PROJECT.md` before proposing
features: it holds the principle, the scope and the milestones.

## Rules

- The player is the cat. If a choice pleases humans but not cats, the cat wins.
- **No AI attribution** in commits or pull requests: no co-author lines, no
  "generated with". CI checks the whole history.
- Work on a branch and by pull request. Never push to `main`.
- The package ID is `fyi.santtu.catgame`, for good. Never change it.
- Ask the owner before installing tools, or adding any
  Android permission. There is no internet permission, ever.
- No recreation of the reference video's set, and no footage from it.
- `../path-of-leash-resistance` is a read-only reference for the export
  script, CI, icon generator, Back/pause/safe-area handling, synthesized audio
  and the test runner. Do not copy its `game.gd`, menus or world code.
- **Visual design and prose (no generic AI/vibecoding tropes):** Keep the game
  and `site/` faithful to Eat Prey Nap's warm straw/night/grey flat-print
  aesthetic. Avoid telltale AI-slop UI tropes (thick colored left- or top-borders
  on rounded dark cards, glowing neon borders/dots, generic gradient-text
  headings, cluttered pill-badge walls) and AI prose tropes (em-dash overuse,
  generic buzzwords like "delve"/"seamless"/"elevate", "not just X, it's Y").

## Tech

- Godot 4.7, GDScript only, GL Compatibility.
- Art is drawn in `_draw()`; sound is synthesized in `src/audio/sfx.gd`. The
  only image files are the icons, made by `tools/make_icon.gd`. Never edit
  them by hand.
- Scripts `preload` each other; no `class_name`, so tests run without an import.

## Layout

```
main.gd, main.tscn      start screen <-> play; input, pause, Back, options
src/sim/                prey_brain.gd (cover, paws, pins, boldness: any prey);
                        mouse_brain.gd, bug_brain.gd, fish_brain.gd (their
                        chases); mix.gd (who is next); difficulty.gd; session.gd
                        (prey, eat, nap).
                        Pure: no nodes
src/input/paws.gd       touches -> paws, resting pads, the corner exit
src/view/               prey_view.gd and one view per prey; palettes, mounds
                        (also leaves and lily pads), floor and border, start
                        screen, treat and nap
src/audio/sfx.gd        synthesized sounds (autoload Sfx)
src/screen.gd           pixels <-> mm, safe area
src/settings.gd         the human's choices, user://settings.cfg
tests/                  test_*.gd, headless, all run by CI; prey_check.gd has
                        what every prey must pass
tools/                  run_tests.sh, android_export.sh, itch_export.sh, site_build.sh, site_media.gd, make_icon.gd, make_ico.py, shots.gd, store_art.gd (store pictures, into build/art), clip.gd (a filmed hunt)
store/                  the store pages' text, and Android's icon layers
```

## Things that are easy to break

- **Millimetres.** The simulation is in mm of real screen. Input divides by
  `ppm`, the views multiply by it as they draw. Do not scale a node instead:
  that blows the one-pixel antialias feather up into a blur.
- **Act on press.** `brain.press()` runs inside the input event. Never queue a
  press for the next frame. `Input.use_accumulated_input` stays off.
- **No mouse/touch emulation.** Both project settings are off, or a touch would
  land twice. So Godot's `Button` does not see touches; the start screen hit
  tests its own rectangles.
- **Mounds are drawn over the prey.** The mouse's tail is reeled out only as far as
  the mound covers it, and kept straight under there (`tail_out`, `_step_tail`).
- **Back does nothing during play**: cats swipe from the edges. `src/guard.gd`
  (Android pinning, PC fullscreen) and `site/guard.js` (web) keep the cat in;
  Esc has to be held, and closing the window in play only leaves play.
- **A good try is a hit.** Near misses do not count towards difficulty.
- **Pausing drops every touch**, because their releases may never arrive.
- `_set`, `_get` and `_notification` are engine virtuals; do not name your own
  functions that.

## itch

`tools/itch_export.sh` builds the web and Windows versions. `itch.yml` runs it
by hand or on a `v*` tag and launches the Windows exe; it publishes on a tag only, and only once the owner has made a GitHub environment
`itch` with `BUTLER_API_KEY` and `ITCH_PROJECT`. Never push a tag unasked.

## Website

`site/` is plain HTML and CSS: no framework, no external requests, relative
links. `tools/site_build.sh` adds the web build at `/play` and checks the
links; `tools/site_media.gd` makes the images. `pages.yml` deploys from
`main` when something the site ships changes, only once the owner has set Pages to GitHub Actions and the
repository variable `SITE_LIVE` to `true`.

## Logo

A cat in a badge: it hunts, eats and naps, and curls up and spins one turn with
the badge in between. `site/logo.js` draws it on the website and over Godot's
web loading screen (the Web preset's head include; `itch_export.sh` copies the
file), `src/view/logo_view.gd` on the start screen. Both hold the same numbers
and `tests/test_logo.gd` compares them. Never during play. Reduced motion gets
the nap, still. `node tools/make_favicon.mjs` makes the tab icon.

## Android builds on Windows

`android.yml` builds the APK by hand or on a `v*` tag; pull requests do not, so
build here after changing the export. It needs JDK 17,
an SDK with platform 36 and build-tools 36.1.0, and Godot's Android templates.
A home path with a letter like "ä" breaks Java's sockets ("Unable to establish
loopback connection"). The owner's PC has the SDK and JDK under `C:\Android`
and builds with:

```bash
export JAVA_HOME='C:\Android\jdk-17' ANDROID_HOME='C:\Android\Sdk'
export JAVA_TOOL_OPTIONS='-Djdk.net.unixdomain.tmpdir=C:\Android\tmp'
export GRADLE_USER_HOME='C:\Android\gradle'
```

Then `tools/android_export.sh`, with the variables its header lists.

## Checks before a pull request

```bash
GODOT=godot/Godot_v4.7-stable_win64_console.exe bash tools/run_tests.sh
GODOT=godot/Godot_v4.7-stable_win64_console.exe bash tools/site_build.sh   # if site/ or the web build changed
godot/Godot_v4.7-stable_win64_console.exe --path . --script res://tools/shots.gd   # then look at shots/
```

Commit the `.uid` and `.import` files Godot makes. Keep tuning values in named
constants. The export's permission and SDK levels are checked on the built APK
by `.github/workflows/android.yml`.

## Going easy on GitHub

A sister repository was blocked for overloading GitHub. Test on this machine
before pushing; push a branch once it is believed done, not after every commit,
and open it as a draft until then. Batch related work: at most 4 pull requests a
day, 2 open at once, and do not stack them. No pictures in branches beyond the
icons and the site's few. No polling of checks and no watching of runs: read
them once, when asked. Nothing that runs on every push to `main`, and no new
workflow trigger, cache or artifact without Santtu's word.
