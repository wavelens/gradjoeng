# Setup: settings, look, fonts, music, launcher

## Settings

`s` (or the small gear at the top right) opens the settings panel: every option of the command line on four pages (the clusters, the look, the console, the source), each with a mark for where its value comes from: the built-in value, the settings file, the command line of this run, or a change that is not saved yet. A change is on the running console at once, without a restart: the sky and the typeface change in place, and a cluster that is added, changed or removed opens or closes only its own connections and bodies while the others go on. `save` writes what stands now to the settings file, so the next start without arguments comes up the same way; `revert` goes back to the file's values with this run's command line over them, and `defaults` to the built-in values (the clusters stay).

The order is: built-in values, then the settings file, then the command line. An argument wins for its run and is only kept when you save; clusters named on the command line (`--url ...`) take the place of the saved list for that run, and a source named there (`--url`, `--file`, `--demo`) is the one shown whatever source the file keeps. A console started with no arguments and no settings file opens the panel on the clusters.

The file is `gradjoeng.cfg` in Godot's user data directory: `~/.local/share/godot/app_userdata/gradjoeng/` on Linux (under `$XDG_DATA_HOME` when that is set), `~/Library/Application Support/Godot/app_userdata/gradjoeng/` on macOS, `%APPDATA%\Godot\app_userdata\gradjoeng\` on Windows. It is plain text: `[settings] version`, the options in `[options]` (the sky's in `[sky]`, the tree view in `[view]`) and one `[cluster.N]` section per cluster, in order; only what differs from the built-in value is written, and the file is replaced whole on a save. A token or a dispatch key is never in it: the file keeps the paths of the files that hold them (`token_file`, `dispatch_key_file`), the panel shows a path and a mark for whether a file is there, and a token typed as `--token` is used for its run and never saved. `--print-settings` shows what a start would use, `--no-saved-settings` starts from the command line alone, as before there was a file.

In the panel: `Tab` or `1`-`4` change the page, `↑`/`↓` the row, `←`/`→` change a value, `Enter` edits a text (`Enter` takes it, `Esc` leaves it), `p` opens the file picker on a path, `Ctrl+S` saves, `Ctrl+Z` reverts, `Ctrl+0` the defaults; on the clusters `PageUp`/`PageDown` pick a cluster, `n` adds one, `Delete` removes it, `Ctrl+↑`/`Ctrl+↓` move it and `t` opens its connections again (after its token file was written anew, say). `Esc` or `s` closes it. `--splash` is a start of its own and not in the panel.

## Option notes

The [README](../README.md#options) has every option in one table. The longer notes:

- `--startup-wait SECONDS`: How long the [startup screen](scene.md#startup-screen) waits for a first answer of any feed before the console starts without one, from `0` (at once) to `60`. A feed that is down then joins the running console when it answers; see [Links that are down](scene.md#links-that-are-down).

- `--screen-fx N`: How much the screen moves by itself, from `0` (a still screen) to `1`: the lens's tears, its rows' wobble and its grain, and the camera's shake. The tears come in bursts of a fifth of a second, when the link's state changes or the stream is heavy, at most one in ten seconds; they are not held for as long as the link is slow or busy. The lens's still parts (the curve, the fringe, the vignette, the scan lines) stay.

- `--view-only`: Nothing of a control server: none is asked, the controls panel and its key `c` are not offered, and nothing about a control server is shown. Without the flag, a control server that has never answered since the start shows as one dim line on the panel (`view only: no control server`); errors, addresses and counts of seconds are for a server that did answer and then went away.

- `--solver-dial plane|facing`: The rest plane of the node planner's three hexagons, with the dial's marks and the ceiling's ring: `plane` is the plane of the orbits, parallel with the system (seen on edge from a camera in that plane); `facing` is the plane square to the line of sight, so at rest they face the viewer from everywhere. The axes the hexagons turn about while the planner works are that plane's own either way. See [Node planner](planner.md#node-planner).

- `--font-dir DIR`: A directory of font files of your own. With Berkeley Mono's files in it (`BerkeleyMono-UltraCondensed.ttf` and `BerkeleyMono-Bold-UltraCondensed.ttf`, or other cuts of it) every text is drawn in that face; the console brings no such file and never fetches one: see [Typeface](#typeface). Without them the console draws in Iosevka.

- `--music-dir DIR`: A directory of audio files of your own (`.ogg` in Ogg Vorbis, `.mp3`), played behind the console one after the other in the order of their names, and round again. The console brings no music and never fetches any; without a directory, or with nothing in it that can be read, there is none and no button. See [Music](#music).

- `--calm`: A still screen, the same as `--screen-fx 0`, for a recording or a long watch: a change of state still shows, and at once (a body at its new place, a new colour, a new number), and nothing loops, pulses, blinks, drifts or travels by itself: no comet, spark, flare or wave flies (what it carried has arrived), no ring, light, dash or reticle turns, blinks, marches or scans, and the camera does not sway. The bodies stand on their orbits too (before, `--calm` left the scene's own motion going; it does not any more), so two pictures a few seconds apart differ only by what changed in between. What is left is the mark of a change, which fades once (a flash on a body, a body that comes or goes).

- `--comets N`: How many comets a flow of data sends, from `1` to `16`. `1` is one comet per worker message, per substituted build and per cache write, with a short trail. More sends that many down each of those flows a moment apart, so a flow reads as a stream, with trails about 2.6 times as long, and puts streams on the flows that had none: every dispatch (server to worker), every build that ends well (its dot to the server), every build an evaluation's graph adds (server to evaluation) and every build stored in a cache (its dot to the cache). At most 1400 comets fly at once; past that the extra ones are left out.

- `--max-fps N`: The most frames a second the console draws, from `0` (no cap) to `360`. The display's vertical sync is the first limit, but it is the window system's to give: where it does not take (some compositors, a covered window) or the display is faster than the view needs, the main loop would otherwise run as fast as one core lets it, and the console would hold that core for nothing. `60` draws every animation as smoothly as a 60 Hz display shows it; a higher number is smoother on a faster display and costs the processor in proportion, a lower one is cheaper. A minimized window is drawn 5 times a second whatever the number (the feeds are still read). Also in the [settings panel](#settings) (`max fps`), where a change takes at once.

- `--sky NAME`: The sky behind the scene, by name: `classic` (the grey-blue band and its stars, as it always was), a colour scheme of the celestial sky (`indigo`, `violet`, `teal`, `ember`, `amber`, `emerald`, `silver`) or `plain` (one dark colour, nothing drawn: for a recording or a slow GPU). `crimson`, `gold` and `mono` are other names for `ember`, `amber` and `silver`. See [Sky](#sky).

- `--fleet-url URL`: JSON feed of the build fleet behind the workers (a Slurm cluster, for example), shown as moons and a band under the Gradient view; with `--url` alone the server's `/fleet` is probed and the fleet layers stay off unless it answers as a feed; see [Fleet feed](fleet-feed.md#fleet-feed)

## Sky

Without a flag the sky is the classic one: a dim grey-blue galactic band and its stars. `--sky` with a scheme's name gives the celestial sky instead, drawn by the same shader with no texture: a deep base in the scheme's colour, a faint galactic band with dust lanes that crosses the resting view from corner to corner, two nebulae (a soft body with thin filaments at its rim) and a star field of small sharp stars, most of them faint, with a few bright ones in a colour temperature each. It is a background: every scheme is far darker than the bodies, the comets and the lines in front of it, and the schemes whose hue the scene uses for a state (`ember` beside the red of a failure, `emerald` beside the green of a finished build, `amber` beside an evaluation, `teal` beside the workers) are darker and greyer than the others. Nothing in it is random: the same flags give the same sky on every run. A still grain a fraction of a display step wide keeps its slow gradients from banding.

`--sky` picks the scheme and the `--sky-*` flags tune it (the [options](../README.md#options) table has the ranges). A sky flag never stops the launch: a name or a colour that is none keeps what was set and says so in the terminal, and a number outside its range is held at the range's end. The only thing in a celestial sky that moves is the bright stars' twinkle (nothing moves in the classic or the plain one); it follows `--screen-fx` and stops with `--calm` or `--sky-twinkle 0`, and the sky is then drawn into its reflection map once instead of every frame. `--sky-color` or `--sky-accent` without `--sky` gives a celestial sky in those colours. The classic sky takes `--sky-band` and `--sky-star-light` and none of the colours or the other numbers; `--sky plain` takes `--sky-color`. The tree view keeps its own plain background.

The same settings stand in the settings file (`gradjoeng.cfg` in Godot's user data directory, beside the remembered tree view), written there by the [settings panel](#settings) or by hand; a flag wins over it:

```ini
[sky]
scheme="violet"
hue=-0.3
nebula=1.5
star_light=0.8
```

The keys are `scheme`, `color`, `accent`, `hue`, `nebula`, `band`, `stars`, `star_light` and `twinkle`.

## Typeface

Every text element (the header, the feeds, the fleet band, the list, the controls panel, the labels in the view) is set in [Iosevka](https://github.com/be5invis/Iosevka), a narrow monospace, at compact sizes with tight spacing, so the feeds and lists show more rows and the columns stay aligned. The Nix package fetches its regular and bold faces from the upstream release (`nix/packages/iosevka-fonts.nix`; SIL Open Font License 1.1, the license installed beside the fonts) and points the binary at them with `GRADJOENG_FONT_DIR`. Outside Nix, set that variable to a directory holding `Iosevka-Regular.ttf` and `Iosevka-Bold.ttf`, or install Iosevka on the system; without either the console draws in the system monospace, laid out the same way. By default the text is set in a narrow set of those two faces, 85% of their width (`--font-width regular` draws them as they are cut). The upstream release has no cut narrower than its regular one, so the Nix package makes the narrow set from the two faces it fetched (`nix/packages/narrow-font.py`: every outline and every advance at 85% across, the heights as they are, so the stems across are thinner by the same share; a face narrowed by rule, not redrawn) and installs `Iosevka-Narrow-Regular.ttf` and `Iosevka-Narrow-Bold.ttf` beside them; no font file is in the repository. Outside Nix, run that script over the two faces (it needs Python with fontTools: `narrow-font.py Iosevka-Regular.ttf Iosevka-Narrow-Regular.ttf 0.85`) and put the results in the font directory; without them the console draws the regular width, and only the node planner's console narrows its own text as it draws. With a directory of font files of your own (`--font-dir DIR`, the environment's `GRADJOENG_EXTRA_FONT_DIR`, or the Nix package's `extraFontDir`, a path that is named to the binary and not copied) that holds Berkeley Mono, every text is drawn in that face instead, as its files are cut. That face is licensed, so the repository and the package carry none of its files and nothing fetches them: you put the files you hold a licence for there. The console takes the files whose names say `berkeley` (`.ttf`, `.otf`, `.woff2`, `.woff`): the regular is the one without a weight or a slope in its name (no `bold`, `light`, `italic`, `oblique`), the bold the one with `bold` alone, and with the narrow width asked for a file with `condensed`, `narrow` or `compact` in its name before one without. Without a regular file of the face the console draws in Iosevka. The headline feed keeps 14 rows and wraps long lines to its width measured in the loaded face, with the wrapped part hanging under the text column; the event stream's rows use the tight column form (`12-27 1:05AM  watch    text`).

## Music

With `--music-dir DIR` (or `GRADJOENG_MUSIC_DIR` in the environment, or the Nix package's `musicDir`: `gradjoeng.override { musicDir = "/path/to/music"; }`, a path that is named to the binary and not copied) the console plays the audio files of that directory behind the view: the `.ogg` (Ogg Vorbis) and `.mp3` files of the directory itself, in the order of their names (digits by their number, so `2` comes before `10`), one after the other, and from the first again after the last. Each file is read where it lies when its turn comes: nothing is imported or copied, the repository and the package carry no music, and nothing fetches any. A file that cannot be read as audio is named in one line of the console's output and left out. Without a directory, or with nothing in it to play, there is no music and no button.

The music's button stands in the chrome at the top right, left of the settings' gear and the controls' tab: a note, three level bars and, past a thin line, the mark of the next track. A click on the note or the bars (or `z`) plays the music or holds it where it is; a click on the mark, the right button anywhere on the button, or `n` goes to the next track; the wheel over the button turns the volume, two decibels a notch between -40 dB and 0 dB, shown as the line along the button's bottom edge. The bars step while the music plays and lie flat while it is held, and the note is struck through at the quiet end, where the music is muted. With `--calm`, and while the console is paused, the bars stand still; the music goes on (the pause is of the view). The button takes the pointer on its own rectangle only. With a picture named `cover` beside the music (`cover.jpg`, `cover.png` or `cover.webp`), the pointer over the button shows it under the button, small, in a flat frame; it is read where it lies, as the music is.

Naming a directory is the asking, so the first run plays, at -18 dB. After that the console starts as it was left: playing or held, at the volume it had, on the track whose turn it was (from its start). What the button and the keys change is written to the console's settings file at once (`music_playing` and `music_volume` in `[options]`, the track in `[music]`). The directory, the switch and the volume are also rows of the [settings](#settings) panel's console page (`music dir`, `music plays`, `music dB`), live as every row there: another directory starts from its first track. `--splash` plays nothing.

## App picker

On Linux the package ships a desktop entry and its icon (`share/applications/gradjoeng.desktop`,
`share/icons/hicolor`), so after `nix profile install .` the desktop's app picker lists Gradjöng.
The entry starts the program with no arguments; a launcher with your own `--url` and
`--token-file` is a desktop entry of your own whose `Exec` names them (`Icon=gradjoeng` finds
the same icon). The entry's `StartupWMClass` is `org.godotengine.Godot`, the id Godot gives
every project's window on Wayland, so the dock shows this entry's icon for the running window.

On macOS the `release` package holds `Applications/gradjoeng.app` with the same icon, but a Nix
profile is not a place Launchpad or Spotlight look: copy or alias the bundle into `~/Applications`
to have it listed. `icons/gradjoeng.icns` is there for a bundle of your own.

The icon's source is `icons/gradjoeng.svg` (`icon.svg` is the same drawing for Godot); the sized
PNGs, the `.icns` and the `.ico` under `icons/` are rendered from it. The 16 and 32 pixel sizes
come from `icons/gradjoeng-small.svg`, the same drawing with heavier rings.
