<h1 align="center">Gradjöng</h1>

<p align="center"><b>Gradient CI, live in 3D.</b> Every evaluation, build and cache push as a body in orbit.</p>

<p align="center">
  <a href="https://github.com/wavelens/gradient">⚙️ Gradient</a>
  •
  <a href="https://wavelens.github.io/gradient">📖 Documentation</a>
  •
  <a href="https://matrix.to/#/#gradient-ci:matrix.org">💬 Matrix Chat</a>
</p>

https://github.com/user-attachments/assets/bd733d97-fd8b-4439-b880-04387ba1e073

A Godot view of a [Gradient](https://github.com/wavelens/gradient) instance: the server as a sun, workers on a ring around the server (the ring widens as workers crowd it, and the camera slides out with it while no body is held), proxies as asteroids close to their workers, evaluations and builds orbiting as cel-shaded bodies (a building evaluation wears a breathing ring with sparks circling it instead of the word), binary caches above and proto traffic as comets. A substituted build streaks in on a comet from a cache of the instance, or, when none can be credited, from a beacon at the rim labelled `substituter`.

## Usage

```sh
# Replay a recorded event log at 4x speed
nix run . -- --file events/1.log --speed 4

# Live view of a Gradient instance
nix run . -- --url https://gradient.example.com --token-file token.txt --poll 5

# Godot editor binary instead of the release build
nix run .#gradjoeng -- --file events/1.log
```

## Options

| Flag | Default | Description |
|---|---|---|
| `--file FILE` | | Event log to replay; exclusive with `--url` |
| `--url URL` | | Gradient instance to stream events from |
| `--token-file FILE` | | File containing the API token, exclusive with `--token`; see [API Key](#api-key) |
| `--token TOKEN` | | API token, for `--url` only. Prefer `--token-file`, since other users on the computer can see it in the process list. |
| `--hide-private-names` | off | Show only the names of public projects and caches when `--url` is present. |
| `--poll SECONDS` | `5` | Interval for worker load and network polling |
| `--speed SPEED` | `1` | Replay speed of `--file` |
| `--size WxH` | `1280x800` | Window size |
| `--fullscreen` | off | Start in fullscreen |
| `--banner DECT` | hidden | "See your Nix Flake building" banner with Matrix and Dect number after idle time; `""` omits the Dect |

## Live Data

With `--url`, Gradjöng reads:

- `api/v1/metrics/events`: event stream
- `api/v1/board/workers`: connected workers, their names, the proxy that added them and worker color by CPU load (green-blue-red, unstable at 90%+)
- `api/v1/board/network`: average worker throughput (`UTIL`)
- `api/v1/board/jobs/dispatched` and `api/v1/board/jobs/pending`: names of evaluations and exec jobs, the evaluation of a build job or an upload and the evaluations that are still active
- `api/v1/caches`: caches of the key owner, idle ones included
- `api/v1/builds/{build}/log` (`POST`): the held build's log, streamed as NDJSON while it runs

Every poll is watched: a request that receives nothing for 12 seconds is dropped, a failed path waits 1 second before its next try and doubles the wait up to 30 seconds, a path that answered slowly is polled less often, and the first success resets all of it. While the polls fail, the telemetry readout in the top right reads `RECONNECTING Ns` with a red dot, and after 30 seconds of that the event stream is dropped and reconnected so it comes back as soon as the link does. The animation never waits on the network.

The headline feed at the bottom left names the newest events. When no headline has arrived yet, or the newest one is a minute old, its bottom line says `no headlines yet` or `quiet for 3m`, so a quiet instance never looks like a missing feed.

## API Key

Set up live view with an API key. Create the key as a Gradient superuser in `Settings -> API Keys`. Set `readSuperuser` on the key and leave out any project or cache pin. Without this permission, Gradjöng can't read the event stream. All Gradjöng requests are read requests, so the key doesn't need `writeSuperuser`. To see the name of a cache, the key needs `viewCache` and the key owner needs membership in that cache. Gradjöng shows other caches by ID. API keys get a single check at startup. Rejected keys make Gradjöng exit and print the missing permissions.

Gradjöng can display cache and protocol traffic only for the connected instance when several server instances run.

## Controls

A click on a body holds it: the camera locks on it, a marker turns around it, and a card at the right edge draws its facts as rows: a build's state, evaluation, worker and output; an evaluation's done bar, builds by state, shards, worker, uploads and quiet time; a worker's link, CPU and network, evaluations, builds, exec guests and proxy; a cache's activity, stored paths and uploads. The held body's card wears `SELECTED`; the pointer over another body previews that body's card. A held build's log streams into a pane under the card, live until the build ends; a follow toggle in the pane's caption row is lit while the box follows the newest line, scrolling up holds the view (new lines no longer move what is being read, even as the oldest are cut above it), and scrolling back to the bottom, a click on the toggle or `\` follows again. Every drawn cell of the card gets a hover box beside the panel after a short dwell, with the facts behind it; the box stays put while the pointer crosses to it and for half a second after the pointer leaves, so it can be reached and clicked. A clipboard glyph on the card copies the body's id, two on the log pane copy the whole log or the page in view, and a click on a hover box copies its lines.

| Key | Action |
|---|---|
| Click | Hold the body under the pointer; a second click releases it |
| `esc` | Release the held body; with none held, quit |
| `y` | Copy the shown card's id |
| `[` / `]` | Page the held build's log |
| `\` | Follow the end of the held build's log again, or hold the view |
| `space` | Pause; afterwards a live view skips to the current state |
| `+` / `-` | Replay speed |
| `F11` | Fullscreen |
| Drag / wheel | Orbit the camera / zoom towards the pointer (a pinch zooms too); a held body stays centred |
| `q` | Quit |

## Development

```sh
nix develop
godot --path . -- --file events/2.log
tests/run.sh        # headless Godot tests
nix flake check
```

| Directory | Content |
|---|---|
| `src/model` | Simulation, no nodes, fully tested |
| `src/ingest` | Event sources |
| `src/view` | Per-frame 3D rendering |
| `src/shaders` | Shaders |

## Contributing

Contributions are welcome: see the [Contributing Guidelines](CONTRIBUTING.md).

## License

[MIT](./LICENSE), with license notices following the [REUSE guidelines](https://reuse.software/). Developed by [Wavelens GmbH](https://wavelens.io).
