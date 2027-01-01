<h1 align="center">Gradjöng</h1>

<p align="center"><b>A live 3D view of a <a href="https://github.com/wavelens/gradient">Gradient</a> build cluster.</b><br>
Every evaluation, build, worker and cache is a body in orbit. A planner console, an on-call view and a cost view sit on top.</p>

<p align="center">
  <a href="https://github.com/wavelens/gradient">Gradient</a> ·
  <a href="https://wavelens.github.io/gradient">Documentation</a> ·
  <a href="https://matrix.to/#/#gradient-ci:matrix.org">Matrix chat</a>
</p>

![The system view: a sun for the Gradient server, workers on a ring around it with their build hosts as moons, evaluations in orbit, the title card at the top left and the planner console at the top right](docs/img/system.webp)

```sh
nix run github:wavelens/gradjoeng -- --demo     # no cluster needed
```

Every frame on this page was made without a cluster: the built-in demo, invented names, no network.

## What you see

| | |
|---|---|
| **Sun** | the Gradient server |
| **Planets on the ring** | workers; colour is CPU load |
| **Moons** | the build hosts behind a worker (a Slurm partition, say), each with a ring of what it does now |
| **Bodies in orbit near the sun** | evaluations, each with a dot per build |
| **Stacks above** | binary caches and the sources substituted from |
| **Comets** | traffic: dispatches, cache writes, substitutions |
| **Top left** | the title card: fleet, feed, evaluations, builds, link, clock |
| **Top right** | the planner console (below) and the chrome: findings, settings, controls |
| **Bottom** | headlines (left), traffic (right), the fleet band |

Stills do not show the motion. [The first recording](https://github.com/user-attachments/assets/bd733d97-fd8b-4439-b880-04387ba1e073) does, of an earlier version.

### The planner console

With a node planner in the feed, eight small screens stand at the top right. Each is one flat colour with a three-letter label and cuts from page to page when a plan lands. A click opens every page of every screen at once:

![The planner console opened as a grid: every page of the eight screens MNY, TIM, NOD, MTH, DMD, PRF, MSG and TGT, as bars, plots and tables in flat colours](docs/img/planner-console.webp)

| Screen | Answers |
|---|---|
| `MNY` | What does the fleet cost an hour, planned and now, against its ceiling? |
| `TIM` | Within how many seconds is the work at hand done, against the target? |
| `NOD` | Which nodes does the plan keep, add and release, per type and pool? |
| `MTH` | How was the plan solved (exact or fallback), and what did the other objective offer? |
| `DMD` | How much work waits, and what do the autoscalers ask for and have? |
| `PRF` | Is the planner doing its job: wait, money, fit, solver health? |
| `MSG` | What did the planner last say? |
| `TGT` | Which node is under the reticle now, and what is the plan's word for it? |

`MNY`, `TIM` and `NOD` wear the colours of the three hexagon rings round the sun (violet, cyan, pink): the same three quantities, drawn in the scene. A bound screen turns amber, as `MNY` is above while a spend ceiling binds. What stands badly on `PRF` flashes red. Details: [docs/planner.md](docs/planner.md).

### The other views

<table>
<tr>
<td width="50%"><img src="docs/img/resolve.webp" alt="The resolve view: four findings at the left with the worst first, the picked finding's evidence as bars, and the levers below in three columns: look, with a way back, no way back"><br><b>Resolve</b> (<code>!</code>): what is wrong now, the evidence, and the levers that answer it. Nothing changes without a reason, a preview and a confirmation.</td>
<td width="50%"><img src="docs/img/tree.webp" alt="The tree view: the same cluster as an indented tree of workers, hosts, caches and evaluations in two columns, in muted colours"><br><b>Tree</b> (<code>f</code>): the same bodies as one indented tree, no flash. For reading, not watching.</td>
</tr>
<tr>
<td><img src="docs/img/cost.webp" alt="The cost view: a price tag per hour under every machine, and a box under the sun with the burn per hour, the money spent today and a line per instance type"><br><b>Cost</b> (<code>$</code>): what each machine costs an hour, the burn, the money per evaluation. Estimates at list price, not a bill.</td>
<td><img src="docs/img/queue.webp" alt="The queue inspector: a chart per partition, filter chips, and one row per scheduler job with bars for its wait, cpus and memory"><br><b>Queue inspector</b> (<code>w</code>): every scheduler job as a row, with filters by partition, state and pending reason.</td>
</tr>
<tr>
<td><img src="docs/img/settings.webp" alt="The settings panel on its look page: sky swatches, sliders for the sky and the screen effects, the font width, and save, revert and defaults at the foot"><br><b>Settings</b> (<code>s</code>): every option of the command line, live, on four pages. <code>save</code> makes the next bare start come up the same.</td>
<td><img src="docs/img/startup.webp" alt="The startup screen: the logo, three hexagon rings round a sun, on a dark sky with one line of text under it"><br><b>Startup</b>: the rings click round until each feed has had data. A link that is down never holds the view up.</td>
</tr>
</table>

Also there: the list of every body with a filter (`l`), the controls panel (`c`), the instance-type panel (`v`), several clusters side by side (`,` `.`), and a music button.

## Quick start

Needs [Nix](https://nixos.org) with flakes. Nothing else is installed.

**1. The demo.** No server, no token, no network:

```sh
nix run github:wavelens/gradjoeng -- --demo
```

On aarch64-linux use `nix run github:wavelens/gradjoeng#gradjoeng -- --demo` ([why](#platforms)).

**2. A replay** of a recorded event log, from a clone:

```sh
git clone https://github.com/wavelens/gradjoeng && cd gradjoeng
nix run . -- --file events/1.log --speed 4
```

**3. A live Gradient instance.** Create an API key as a Gradient superuser (`Settings -> API Keys`), set `readSuperuser` on it, pin it to no project or cache, and put it in a file, one line:

```sh
nix run github:wavelens/gradjoeng -- --url https://gradient.example.com --token-file token.txt
```

That is the whole Gradient view. Every request is a read.

**4. With greydient, or a bridge of your own.** The fleet, the planner, the costs and the levers are not in stock Gradient. They come from greydient, a fork of Gradient, and the bridge that runs beside it ([which feed comes from where](#stock-gradient-or-greydient)), or from a service of your own that answers the same routes. A bridge that serves them under the server's own URL needs no more flags; `/fleet`, `/control` and `/events` are probed:

```sh
nix run github:wavelens/gradjoeng -- --url http://127.0.0.1:8080 --token-file token.txt
```

Feeds that live elsewhere are named, with who sits at the console for anything that changes something:

```sh
nix run github:wavelens/gradjoeng -- \
  --url http://127.0.0.1:8080 --token-file token.txt \
  --fleet-url http://127.0.0.1:8081/fleet \
  --control-url http://127.0.0.1:8082 \
  --events-url http://127.0.0.1:8081/events \
  --operator ops
```

**5. Several clusters**, each a star system of its own. The flags after a `--url` belong to it:

```sh
nix run github:wavelens/gradjoeng -- \
  --url http://127.0.0.1:8080 --token-file token-a.txt \
  --url http://127.0.0.1:8090 --token-file token-b.txt
```

**6. No arguments.** A first bare start opens the settings panel on its clusters page. Fill it in, `save`, and every later bare start comes up that way.

## Keys

| Key | Does |
|---|---|
| Drag, wheel | Orbit and zoom. The camera is always centred on a body |
| Click | Follow the body under the pointer; again to let go |
| `Home`, `0` | The resting view of the whole system |
| `,` `.` | Previous, next cluster |
| `Space` | Pause everything; resume reads the current state again |
| `f` | Tree view |
| `l` | List of every body, with a filter box |
| `!` | Resolve view; `#` opens it on the planner's inputs |
| `p` | Planner console |
| `$` | Cost view |
| `w` | Queue inspector |
| `b` | Fleet band: strip, or strip with host tiles |
| `m` | Fleet moons |
| `g` | Headline and traffic feeds |
| `c` | Controls panel; `a` arms it; a control's own key arms, then fires |
| `v` | Instance-type panel |
| `t` | The server's machine and the types it could run on |
| `s` | Settings |
| `z` `n` | Music: play or hold, next track |
| `[` `]` `\` | Page the output pane; follow the log's end |
| `y` | Copy the shown card's id (controls panel open) |
| `+` `-` | Replay speed |
| `F11` | Fullscreen |
| `Esc` | Close the topmost open thing. Never quits |
| `q` | Quit |

Panels have keys of their own; each shows them as a strip at its edge. The long table is in [docs/scene.md](docs/scene.md#keys-in-full).

## Options

Every option is a flag, a row of the settings panel and a key of the settings file. The tables are the rows of `src/model/option_table.gd`; `--print-settings` prints each with its value and where that comes from.

**Clusters (repeat after each `--url`)**

| Flag | Value | Default | In `gradjoeng.cfg` | What it does |
|---|---|---|---|---|
| `--url` | `URL` |  | `[cluster.N] url` | A Gradient server. Repeatable: each `--url` starts another cluster, and the cluster flags typed after it belong to it. |
| `--token-file` | `FILE` |  | `[cluster.N] token_file` | File with that server's API token, one line. |
| `--token` | `TOKEN` |  | never saved | The token itself. Shows in the process list; never saved. Prefer `--token-file`. |
| `--fleet-url` | `URL` |  | `[cluster.N] fleet_url` | Fleet feed. Without it `<url>/fleet` is probed once. |
| `--control-url` | `URL` |  | `[cluster.N] control_url` | Control server. Without it `<url>/control` is probed once. |
| `--events-url` | `URL` |  | `[cluster.N] events_url` | Operator event stream. Without it `<url>/events` is probed once. |
| `--dispatch-key-file` | `FILE` |  | `[cluster.N] dispatch_key_file` | File with the key sent as `X-Dispatch-Key` with any request that changes something. Only the path is kept. |
| `--hide-private-names` |  | off | `[cluster.N] hide_private_names` | Show only the names of public projects and caches. |
| `--poll` | `1`..`60` | `5` | `[cluster.N] poll` | Seconds between polls of the Gradient boards. |
| `--fleet-poll` | `1`..`60` | `5` | `[cluster.N] fleet_poll` | Seconds between polls of the fleet feed. |
| `--control-poll` | `1`..`60` | `5` | `[cluster.N] control_poll` | Seconds between polls of the control server. |

**Look**

| Flag | Value | Default | In `gradjoeng.cfg` | What it does |
|---|---|---|---|---|
| `--sky` | `classic` `indigo` `violet` `teal` `ember` `amber` `emerald` `silver` `plain` | `classic` | `[sky] scheme` | The sky behind the scene. `plain` draws nothing: for a recording or a slow GPU. |
| `--sky-color` | `RRGGBB` |  | `[sky] color` | Base colour of a scheme sky, `RRGGBB`. |
| `--sky-accent` | `RRGGBB` |  | `[sky] accent` | Nebula colour, `RRGGBB`. |
| `--sky-hue` | `-1`..`1` | `0` | `[sky] hue` | Turns the scheme's colours. |
| `--sky-nebula` | `0`..`2` | `1` | `[sky] nebula` | Nebula strength. |
| `--sky-band` | `0`..`2` | `1` | `[sky] band` | Galactic band strength. |
| `--sky-stars` | `0`..`2` | `1` | `[sky] stars` | How many stars. |
| `--sky-star-light` | `0`..`2` | `1` | `[sky] star_light` | How bright the stars are. |
| `--sky-twinkle` | `0`..`1` | `0.5` | `[sky] twinkle` | How far the bright stars breathe. |
| `--font-width` | `narrow` `regular` | `narrow` | `[options] font_width` | Text width: the narrow set (85%) or the face as cut. |
| `--font-dir` | `DIR` |  | `[options] font_dir` | A directory of your own font files. Also `$GRADJOENG_EXTRA_FONT_DIR`. See [Fonts](#fonts). |
| `--screen-fx` | `0`..`1` | `0.4` | `[options] screen_fx` | How much the screen moves by itself (lens tears, grain, camera shake). `0` is a still screen. |
| `--calm` |  | off | `[options] calm` | A still screen: nothing loops, pulses or travels; a change still shows at once. |
| `--comets` | `1`..`16` | `4` | `[options] comets` | Comets per flow of data. |
| `--solver-dial` | `plane` `facing` | `plane` | `[options] solver_dial` | Rest plane of the planner's three rings: the orbits' plane, or facing the viewer. |
| `--flat`, `--tree` |  | off | `[view] flat` | Start in the tree view. |

**Console**

| Flag | Value | Default | In `gradjoeng.cfg` | What it does |
|---|---|---|---|---|
| `--operator` | `NAME` |  | `[options] operator` | Who sits at this console: sent as `by` with every request that changes something. Without it those stay off. |
| `--view-only` |  | off | `[options] view_only` | Ask no control server and offer no controls. |
| `--startup-wait` | `0`..`60` | `4` | `[options] startup_wait` | Seconds the startup screen waits for a first answer before the view opens anyway. |
| `--window`, `--fullscreen` | `windowed` `maximized` `fullscreen` | `maximized` | `[options] window_mode` | How the window stands. |
| `--size` | `WxH` | `1280x800` | `[options] size` | Window size when windowed. Given alone it implies `--window windowed`. |
| `--max-fps` | `0`..`360` | `60` | `[options] max_fps` | Frame cap. `0` is no cap. |
| `--banner` | `DECT` | off | `[options] banner`, `banner_dect` | An idle-time banner with the Matrix room and a DECT number (`""` omits the number). |
| `--music-dir` | `DIR` |  | `[options] music_dir` | A directory of your own audio files. Also `$GRADJOENG_MUSIC_DIR`. See [Music](#music). |
| (file only) |  | on | `[options] music_playing` | Whether the music plays. Set by the music button. |
| (file only) | `-40`..`0` | `-18` | `[options] music_volume` | Music volume in dB. Set by the wheel over the music button. |

**Source**

| Flag | Value | Default | In `gradjoeng.cfg` | What it does |
|---|---|---|---|---|
| `--splash` | `[TEXT]` | off | never saved | Only the startup screen, with `TEXT` under the logo. Nothing is connected to. |
| `--demo` | `[federation]` | off | `[options] demo`, `demo_federation` | The built-in scene: no server, no network. `--demo federation` adds a federated fleet. |
| `--demo-seed` | `0`..`9999` | `0` | `[options] demo_seed` | Seed of the demo: the same seed plays the same scene. |
| `--demo-speed` | `0.25`..`16` | `1` | `[options] demo_speed` | Demo speed against the clock. |
| `--file` | `FILE` |  | `[options] file` | An event log to replay. |
| `--speed` | `0.25`..`16` | `1` | `[options] speed` | Replay speed. |

**Not in the settings file**

| Flag | What it does |
|---|---|
| `--print-settings` | Print every option, its value and its source, then quit |
| `--no-saved-settings` | Neither read nor write the settings file for this run |
| `--settings-file FILE` | Another settings file for this run |
| `--dot-ratio` | Retired. Accepted and ignored, so an old launcher still starts |

Order: built-in value, then the settings file, then the command line. A flag wins for its run and is kept only on `save`. The file is `gradjoeng.cfg` in Godot's user data directory:

| OS | Path |
|---|---|
| Linux | `~/.local/share/godot/app_userdata/gradjoeng/` (under `$XDG_DATA_HOME` when set) |
| macOS | `~/Library/Application Support/Godot/app_userdata/gradjoeng/` |
| Windows | `%APPDATA%\Godot\app_userdata\gradjoeng\` |

```ini
[settings]
version=1

[sky]
scheme="violet"

[options]
comets=2.0
operator="ops"

[cluster.1]
url="https://gradient.example.com"
token_file="/run/secrets/gradient-token"
```

Only what differs from the built-in value is written. A token or a key is never in the file, only the path of the file that holds it. More: [docs/setup.md](docs/setup.md).

## Data sources

Four sources, each optional but the first. The first is the API of stock upstream [Gradient](https://github.com/wavelens/gradient), read as it is. The other three are not part of Gradient: they are served by greydient, a fork of Gradient, and its bridge ([below](#stock-gradient-or-greydient)), or by small HTTP services of your own that answer the same routes. None ships here. `--demo` plays all four from inside the program, through the same parsers.

| Source | Flag | Lights up |
|---|---|---|
| Gradient API | `--url`, `--token-file` | sun, workers, caches, evaluations, builds, traffic, build logs |
| Fleet feed | `--fleet-url` | moons, fleet band, queue inspector, activity links, merge queues, cost view, planner rings and console, machine plates, healer, federation |
| Control server | `--control-url` | `ops` row, controls panel, instance-type panel, resolve view's levers and planner inputs |
| Event stream | `--events-url` | operator lines in the headline feed, an effect on each body a line names |

### Stock Gradient or greydient

greydient is a fork of Gradient that builds on a Slurm cluster through grey-havens: one scheduler job per evaluation and system instead of one build per worker slot, and a node planner in the server that sizes the cluster for the work. A bridge, a small HTTP service deployed beside the greydient server, reads the server, the scheduler and the cluster and serves the three feeds. The planner's branch of the fork and the bridge are not published yet, so there is no link to give here; the contracts in `docs/` are what a bridge of your own has to answer.

| What the console reads | Stock upstream Gradient | greydient | Without it |
|---|---|---|---|
| Every `api/v1/...` request of [Gradient API](#gradient-api) below | yes, all of them | yes, unchanged | nothing is drawn: this is the one source that is needed |
| Fleet feed (`/fleet`, `/substitutions`, `/cached`, `/log/...`, `/dispatch/...`) | no | the bridge | `feed none` on the title card; no moons, fleet band, queue inspector, cost view, merge queues or machine plates |
| `solver` in the fleet feed: the node plan | no | the fork's server makes the plan (`GET api/v1/admin/node-plan`, a route stock Gradient does not have) and the bridge copies it into the feed | no planner rings; the console is an unlit strip and `p` answers `this system's feed carries no plan` (`this system has no fleet feed` with no feed at all) |
| `jobs[].evaluations` in the fleet feed | no | the fork's worker, which runs an evaluation as one scheduler job a system; the bridge reads which evaluations a job builds for | hosts and jobs still show; no activity links from an evaluation to its hosts |
| Control server (`/control/...`) | no | a control service beside the bridge | `view only: no control server`; findings still show in the resolve view, levers say `needs: control server` |
| Event stream (`/events`) | no | the bridge | headlines carry Gradient's own events only |

So against stock Gradient with no flags but `--url` and a token, the console is the sun, the workers, the caches, the evaluations, the builds and their logs, and nothing else is missing by mistake.

### Gradient API

Every route in this table is in stock upstream Gradient. Read with `Authorization: Bearer <token>`:

| Request | For |
|---|---|
| WebSocket `api/v1/metrics/events?events=...` | the event stream; needs `readSuperuser` |
| `GET api/v1/board/workers` | workers, names, proxies, CPU load |
| `GET api/v1/board/network` | throughput |
| `GET api/v1/board/jobs/dispatched`, `.../pending` | names of evaluations and jobs, what is still active |
| `GET api/v1/caches` | caches of the key's owner |
| `GET api/v1/evals/{id}` | what an evaluation builds (not asked with `--hide-private-names`) |
| `POST api/v1/builds/{build}/log` | the followed build's log, as NDJSON |

More: [docs/gradient-api.md](docs/gradient-api.md).

### The fleet feed

One `GET` that answers one JSON document. No authentication: keep it on localhost or behind a tunnel. The least that shows a fleet:

```json
{
  "polled_at": "2026-01-01T12:00:00Z",
  "label": "lab",
  "nodes": [{"name": "node-1", "arch": "x86_64", "partition": "batch", "state": "mixed", "cpus_alloc": 8, "cpus_total": 16, "jobs": ["42"]}],
  "jobs": [{"id": "42", "name": "hello-1.0", "partition": "batch", "node": "node-1", "state": "running", "elapsed_s": 125}]
}
```

Every other top-level key is optional and switches one layer on. Unknown keys are ignored.

| Key | Layer |
|---|---|
| `nodes`, `jobs` | moons, band, queue inspector (`jobs[].cpus`, `mem_mb`, `reason`, `wait_s`) |
| `project`, `label`, `error`, `stale`, `stale_s` | the system's name; a feed that is old says so itself |
| `topology` | which worker each partition's hosts orbit |
| `autoscale`, `scaling` | pool targets and gates on the cards |
| `jobs[].evaluations` | activity links from an evaluation to the hosts building for it |
| `substitutions`, `cached`, `evaluations` | where a substituted build came from, which cache holds an output, statuses the event stream never repeats |
| `merge_queues` | gates, ships and queue places |
| `cost` | the cost view |
| `solver` (+ `performance`, `trace`, `considered`) | planner rings and console |
| `dispatch`, `instance_types` | machine plates, the server's own machine |
| `healer` | retries and declines as light |
| `federation` | one instance per node |

Routes beside the document, each optional (a 404 is left alone). `<base>` is the feed's URL without its last path part:

| Request | For |
|---|---|
| `GET <feed>?lean=1&have=<digest>` | the poll itself; may answer `{"unchanged": true, ...}` |
| `GET <base>/substitutions?since=T`, `<base>/cached?since=T` | the long lists, in pages |
| `GET <base>/log/<kind>/<id>?since=N` | a build's or exec job's log through the bridge |
| `POST <base>/dispatch/request`, `.../cancel` | write down (or take back) a request for another server type |

Every field and every drawing rule: [docs/fleet-feed.md](docs/fleet-feed.md), [docs/planner.md](docs/planner.md).

### Control server and event stream

The console never acts on a cluster itself. A lever is a request to the control server, and what it may do is the server's to say.

| Request | For |
|---|---|
| `GET /control/state` | armed, hold, selection, groups of controls, results |
| `POST /control/select`, `/control/armed`, `/control/arm`, `/control/fire` | the controls panel |
| `GET /control/levers`, `/control/lever/whatif`, `/control/lever/plan` | the instance-type panel |
| `GET /control/resolve`; `POST /control/resolve/read`, `/preview`, `/apply` | the resolve view |
| `GET /control/solver/inputs` and the routes beside it | the planner's inputs, staged and dry-run |
| `GET <events>?since=<seq>&wait=<s>` | operator lines `{seq, ts, tag, text, class, refs}` |

Plain HTTP, no authentication of its own beyond the optional `X-Dispatch-Key`. Shapes: [docs/control-server.md](docs/control-server.md), [docs/fleet-feed.md](docs/fleet-feed.md#event-stream).

## Platforms

| Platform | State |
|---|---|
| Linux x86_64 | `nix run`; Wayland or X11 |
| Linux aarch64 | `nix run .#gradjoeng` (the Godot editor binary with the project pack). The default package wants export templates that exist for x86_64 only |
| macOS | `nix run`; the `release` package holds `Applications/gradjoeng.app` |
| Windows | not packaged |

- **Renderer.** Forward+ on Vulkan (through MoltenVK on macOS). Without Vulkan, from a clone: `nix develop -c godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 -- --demo`.
- **Slow GPU.** `--sky plain`, `--calm`, a lower `--max-fps`. Software rendering works and is slow.
- **Launcher.** On Linux the package ships a desktop entry and icons. Details: [docs/setup.md](docs/setup.md#app-picker).

### Fonts

Text is set in [Iosevka](https://github.com/be5invis/Iosevka) (SIL OFL 1.1), in a narrow set at 85% width. The Nix package fetches it; no font file is in this repository. Outside Nix, point `GRADJOENG_FONT_DIR` at a directory with `Iosevka-Regular.ttf` and `Iosevka-Bold.ttf`, or the system monospace is used.

You may point the console at a directory of font files you hold a licence for: `--font-dir DIR`, `GRADJOENG_EXTRA_FONT_DIR`, or `gradjoeng.override { extraFontDir = "/path"; }`. The path is named to the binary, never copied. Today it looks there for Berkeley Mono by file name. Details: [docs/setup.md](docs/setup.md#typeface).

### Music

No audio ships here and none is fetched. `--music-dir DIR` (or `GRADJOENG_MUSIC_DIR`, or the package's `musicDir`) names a directory of your own `.ogg` or `.mp3` files; they play in name order behind the view. Then a button stands in the chrome: click or `z` plays or holds, `n` skips, the wheel sets the volume. Without a directory there is no music and no button.

## Troubleshooting

| You see | Cause | Do |
|---|---|---|
| `The API key doesn't have the readSuperuser permission...` and an exit | the key cannot read the event stream | make the key as a superuser, set `readSuperuser`, pin nothing |
| `Gradient rejected the API token.` | wrong or expired token | check the file's one line |
| `Cannot read --token-file ... or the file is empty`, `Multiple lines in --token-file` | the token file | one line, readable; a relative path is read from the shell's directory |
| `unknown option --x` and the usage, exit 2 | a flag this version has not | `--print-settings` lists what there is |
| `NO SIGNAL` or `RECONNECTING Ns` under a sun | the link is down; what shows is the last answer | nothing: every link is retried, up to 30 s apart |
| `TOKEN REFUSED` under a sun | one of several clusters refused its token | fix its token file; `t` in the settings panel opens its connections again |
| `LINK SLOW 3.2s` | answers come, late | nothing |
| `feed none` on the title card | stock Gradient: it serves no fleet feed at `<url>/fleet` ([greydient's bridge does](#stock-gradient-or-greydient)) | expected; or name one with `--fleet-url` |
| `fleet stale Ns`, dimmed moons | the feed says its own snapshot is old | look at the bridge |
| `view only: no control server` | none answered at `<url>/control`; stock Gradient has none | expected; or `--control-url` |
| `needs: --operator`, `needs: key file` on a lever | a change wants a name, and a key when the server asks for one | `--operator NAME`, `--dispatch-key-file FILE` |
| `needs: control server`, `needs: levers on the control server` | no control server, or one without the resolve routes | expected without one; the findings still show |
| `locked` on the server's machine | the feed takes no request, or wants a key | `--dispatch-key-file FILE` |
| `p: planner console on · this system's feed carries no plan` | no `solver` in the feed | expected without a planner: the node planner is in the greydient fork, not in stock Gradient |
| `$: cost view on, but this system's feed carries no costs` | no `cost` in the feed | expected without one |
| `No export template found ... linux_release.x86_64` while building | the default package on aarch64-linux | `nix run .#gradjoeng` |
| An old build after an update | `nix run github:...` keeps a resolved revision for a while | `nix run --refresh github:wavelens/gradjoeng -- ...` |
| `the settings file is left out: ...` | the saved settings no longer parse as a command line | fix or remove `gradjoeng.cfg`; the run goes on without it |

## Reference

The long form, one page a subject:

| Page | Holds |
|---|---|
| [docs/scene.md](docs/scene.md) | what is drawn and where: bodies, names, the title card, list, tree, startup, links that are down, every key |
| [docs/demo.md](docs/demo.md) | what a loop of the demo shows, and what it cannot |
| [docs/setup.md](docs/setup.md) | settings panel and file, sky, typeface, music, launcher, the longer option notes |
| [docs/gradient-api.md](docs/gradient-api.md) | what is read from Gradient, and the API key |
| [docs/fleet-feed.md](docs/fleet-feed.md) | the fleet feed's fields: fleet, cost, machines, healer, federation, event stream |
| [docs/planner.md](docs/planner.md) | the planner's rings and console, and the `solver` object |
| [docs/control-server.md](docs/control-server.md) | the control server's routes, the resolve view, the levers, the planner's inputs |

## Development

```sh
nix develop
godot --path . -- --demo          # run from source
tests/run.sh                      # the headless suite
nix flake check                   # builds both packages; the suite runs in each
```

| Path | Holds |
|---|---|
| `src/model` | everything that can be said without a node: the world, the feeds' parsers, layouts, the demo. Pure and tested |
| `src/ingest` | the sources: API polls, event stream, fleet feed, control server, replay, demo |
| `src/view` | drawing: the 3D scene, panels, overlays |
| `src/shaders` | shaders |
| `src/main.gd`, `src/cli.gd` | wiring, input, the command line |
| `tests` | `test_*.gd`, found by name; `tests/run.sh` runs them |
| `nix/packages` | the package and the fonts |
| `docs` | the long reference, and `docs/shot.gd` |

**Tests.** A test is a `test_*` method of a `Suite` in `tests/test_*.gd`. The suite runs headless and cannot see pixels.

**Frames.** So look at a frame before shipping anything drawn. `docs/shot.gd` runs the real console and saves PNGs at given moments of the demo: here the system at second 60, then the tree. On a machine without a display:

```sh
Xvfb :98 -screen 0 1600x900x24 &
WARM=50 STEPS="60:shot:system,+2:key:f,+90:shot:tree,+1:quit" SHOT_DIR=/tmp \
  DISPLAY=:98 nix develop -c godot --path . --display-driver x11 --resolution 1600x900 \
  --script docs/shot.gd -- --demo --no-saved-settings --window windowed --size 1600x900
```

Without a GPU point `VK_ICD_FILENAMES` at Mesa's lavapipe (a frame then takes most of a second), or add `--rendering-method gl_compatibility --rendering-driver opengl3` before `--script` with `LIBGL_ALWAYS_SOFTWARE=1`. The script's head lists its steps. The frames on this page were made this way, with the default font.

**Adding a planner screen.**

1. In `src/model/solver_console.gd`: add the label to `LABELS`, write a `<name>_pages()` that returns pages (`card`, `bars`, `plot`, `table`, ...) with the feed fields each reads in `from` and its change marks in `keys`, and add it to `screens()`.
2. In `src/view/solver_console_panel.gd`: give the label a colour in `FIELDS`. A new kind of page needs a branch where pages are drawn. The block is two rows of four; a ninth screen needs the layout looked at.
3. Make `src/model/demo_feed.gd` produce the fields, add tests to `tests/test_solver_console.gd`, name the fields in `docs/planner.md`.
4. Render a frame and look at it.

A new option is one row in `src/model/option_table.gd`: the panel, the file and the command line follow.

## Status

Version 0.9.0. One suite of headless tests covers the model and the parsers; nothing tests the pixels.

| | |
|---|---|
| **Solid** | the Gradient view (events, workers, caches, evaluations, builds), replay, the demo, settings, the tree view, links that drop and come back |
| **Works, needs greydient or your bridge** | everything from the fleet feed, the control server and the event stream: none of it is in stock Gradient. The contracts are in `docs/`; no bridge or control server is in this repository |
| **Experimental** | the resolve view's levers and planner inputs, the federation view, the cost view's attribution. Parts of the planner's scene are switched off for now (the solve's flash, the arcs, the type tokens, the work packets) |
| **Not done** | a release package for aarch64-linux, a Windows package |

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Talk to the maintainers before a large change.

## License

[MIT](./LICENSE), with license notices following the [REUSE guidelines](https://reuse.software/). Developed by [Wavelens GmbH](https://wavelens.io).
