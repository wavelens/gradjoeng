# The control server and the resolve view

## Control server

With `--control-url` (or a server whose `/control/state` answers, probed with `--url` alone), Gradjöng polls a control server, a separate local service (not a part of stock upstream Gradient; greydient, a fork of Gradient, is deployed with one beside its bridge, see [which feed comes from where](../README.md#stock-gradient-or-greydient)) that holds the operator actions for the fleet (drain or resume a host, delete its pod, cancel a job, hold the cluster) behind an ARMED toggle. The header's `ops` row shows what it reports: `ARMED Ns` while the toggle is on, `HOLD` while the cluster is held. There is no dry-run mode: every control runs for real, so point the server at a cluster that may take it. A click on a fleet moon, or on the host's tile in the fleet band, names that host to the server as the selected node (`POST /control/select {"node": ...}`). A control of a dispatching worker or an exec host names that worker first (`POST /control/select {"kind": "worker", "id": ..., "name": ...}`), and the server answers which role it took it as. The server is reached over plain HTTP without authentication, so keep it on localhost or behind a tunnel.

`v` opens the instance-type panel (with a control server that serves `GET /control/levers`: `{levers: [{id, label, kind: exec_hosts | node_group | slurm_partition, current, hosts, busy, awake, allowed: [{type, vcpu, mem_gb, usd_h}], error, mechanism, apply}], error}`, `allowed` being every instance type the class could run on, `usd_h` 0 for a type without a known price, and the optional `awake` how many of the class's hosts run now when it stops idle ones: the class's price counts those, every host without it): a worker class's instance type as a list to pick from. Every type is a row, the current one marked, with what it would change against the current type already worked out in the row: vcpus and memory (the value, the change, a small bar), the price per hour for one host and for the whole class at the count of hosts paid for now (the panel reads the levers again every ten seconds while it shows, so the class's numbers follow hosts that start and stop; green when cheaper, amber when dearer, `?` without a price) and a lamp for whether running work would be disturbed (red, green, or amber when the server cannot tell). Typing filters the list by a part of the type's name, Tab or a click on the sort chip changes the sort (price, vcpu, memory, name), Up/Down and PageUp/PageDown move, Left/Right change the class. Enter or a click picks a row: off the current type that arms it and asks the server what it would mean (`GET /control/lever/whatif?class=..&type=..`: `{from, to, hosts, affected, busy, disturbs (true, false or null for unknown), usd_h_from, usd_h_to, usd_h_delta, mechanism, apply}`), shown beside the list before anything changes: from and to, a pip per host with the ones that would change lit (a stopped host's pip an outline), the price change per hour, the lamp and how an apply would go about it. Under the what-if stands the plan for the pick (`GET /control/lever/plan?class=..&type=..`: `{status: running | done | unavailable, summary, changes: [{address, action}], pending, missing, computed: [..]}`, asked again every few seconds while it runs): the server's own account of what would happen, and where the class's type is under an infrastructure plan tool that tool's read-only plan reduced to the resources this type changes (replaced, created, destroyed, changed in place) and how many other changes are pending whatever the type; when no plan can be computed the box says what is missing in plain words and still shows the computed account, never a bare error. Enter again asks to confirm and once more applies, only where the server says the class's `apply` is `enabled`; a server that only reads answers LOCKED. The lamps under the list show the sequence (ARMED, CONFIRM, APPLYING, DONE; AWAITING OPERATOR and FAILED as their own). Esc clears the filter, then steps back, then closes. `c` opens the controls panel at the right edge: the ARMED badge (`SAFE` while the toggle is off), a header that names what is highlighted (the list's row, else the followed one; never the body under the pointer, so a stray hover cannot change what an armed key acts on; with nothing highlighted it says what can be) with that body's read-only facts (every body gets a drawn card instead of fact lines. The exec job's: the program's name in its state's colour, its state, the worker it runs on, its evaluation, its guest lit while it runs. A binary cache's: its name with what it stored and served, its activity as a dot, a pip per build stored here this session (the ones still flying in counted on), a pip per build the feed's window says is stored here, a pip per substitution served from here, a pip per evaluation uploading here, the names fetched from here in the tooltip. An evaluation's: its name in its phase's colour with the phase and the build count, the finished share as a bar (red once a build failed), a pip per active, queued, good and bad build, a square per shard with how many ended, the evaluating worker as a dot, a pip per cache uploaded to, and how long it has been quiet as a bar filling towards its fade. An evaluation that stands for a queued pull request (the feed's `merge_queues` name its task or its evaluation) also gets a `queue` pip in the entry's state colour (a square for a stacked entry) with the pull request, its place and its state, and the queue's card under its own with that entry outlined. A merge queue's (a body of its own, listed under `l`): the project in the head entry's colour with the depth and the branch (SELECTED while the server holds it, NO READ before the feed read it), the lane: a tile per entry in queue order in its state's colour (merging blue, ready green, checks amber, queued, stuck red; a stacked entry marked), a bar per entry at the head (full while merging, the checks that ended or the time queued against the estimate while checks run, a sliver queued, none stuck; the state's word and the estimate as the value), the head's failing checks as red squares and its running ones as amber dots, and the feed's read as a dot (fresh, stale, or the error); every tile, bar and pip opens a hover box with the entry's facts (the pull request, its place and flags, how long queued and the estimate, its checks by name, who and from which branch, the evaluation or task it stands for), and the tooltip lists every entry. A click on a lane tile picks that entry: the server holds it with the queue (`pr` on the select) and the AUTOVON group's entry controls run on it; the picked tile is outlined. The AUTOVON group on a merge queue is drawn as a card too: AUTOVON in its state's colour (green live, amber paused, the accent while a write runs, dim off) with the repository and branch held and the state as the badge, the picked entry as badges in its state's colour, the direct merge's plan as a dot (green a plain rebase, red a bypass of the branch rules too, amber while the server reads the PR, dim with why it cannot run; the exact `gh pr merge` and every rule change in the hover box) and the last bump-log line (the log's tail in the hover box); its controls: `I` queue status, `H` the bump and merge log, `V` the picked PR's facts; behind ARMED `O` pauses AUTOVON (every queue write refused until `N` resumes it), `J` FLASH OVERRIDE puts the picked entry first in line (GitHub's jump, else every other entry re-queued behind it), `E` enqueues a PR (its number on the text line, else the picked entry), `X` removes the picked entry, `T` re-queues it (its checks restart), and `D` DIRECT MERGE, the elevated control (its button edged red, its label naming the pull request it would merge): the server's merge-force path rebase-merges the picked pull request straight onto the branch, bypassing the merge queue and, for a blocked one the login may bypass, the branch rules (`--admin` with a temporary bypass actor on each ruleset, every change put back after); the plan is read when the entry is picked, the confirm box shows the server's own words and the exact command, and the outcome lands under the button and in the output pane. A build's: its name in its state's colour with the state, the state as a dot, its evaluation as a pip in that evaluation's phase colour, the worker it runs on as a dot in the worker's link colour with the time on it (or that it sits in its evaluation), and its output as a dot: stored in which cache, streaking in from a substituter, or not stored yet; once the healer has judged it, a heal pip in the decision's colour with the verdict (`infra · retried`, `not infra`, `denied`, ...) and the signature as the tooltip, as an exec job's card gets. A substituter's (a source with a stack of its own in the cache band): its name in its own colour with what kind of source it is, this session's streaks against the feed's count as a bar, a pip per streak, the names fetched last as badges, when the last streak came as a dot, the whole recent list in the tooltip. The server's: its name and counts, the link as a dot, a pip per worker in its link state's colour, a pip per evaluation in its phase's colour, the builds as a bar of the building share with the counts, a pip per cache. The HEAL group on the server is drawn as a card too, in place of its lines: HEAL in the mode's colour (green live, amber observe, red off or with the breaker open) with the rule and blacklist counts and the mode as the badge, the hour's retry budget as a bar (amber past half, red when spent), the breaker as a dot with its count or its end, a pip per recent decision in its action's colour (green retried, red a failed retry, accent would retry, amber skipped, dim not infra, purple denied; a square for one the operator fired) with the hour's counts, the last pass as a dot (fresh, stale or in error, with how many retries it still watches), a RUNNING badge while a smart retry runs, and the decisions' words in the tooltip. The node's: its caption, a cpu bar, a pip per job, the disk bar, its partition's hosts as tiles with it outlined, the gate's slots with the target tick and min mark, the pending queue, HOLD / PAUSED badges when set, and the newest inspect as a dot with the server's lines in the tooltip. The worker's: its caption with what it dispatches to or the exec host it is, the link as a dot, cpu and network bars, a pip per build in its state's colour, a square per exec guest, and its gate's rows: a dispatcher's partition hosts and slurm gate, an exec host's state, work, evaluations in flight, open attempts and HOLD / UNSATISFIABLE badges. The groups' text lines and the jobs title give way to a card), then only the controls of that kind of body: a fleet host shows the fleet's group (its live lines and a plain button per control with its key first; the highlighted host is selected on the server before its control arms), a worker shows the groups for its role in the fleet (a dispatching worker the scaling group: the partition's target, replicas, busy and usable nodes, pending jobs and CPUs, min, max, hold and paused flag, with target +1/-1 under a hold, set min, set max, pause and resume the gate, release the hold; an exec host its host group: the host's state, work, open attempts and idle time, with start, stop, hold and release) and the groups for every worker, an evaluation shows the EVALUATION group (`I` summary of the failed builds, `R` retry as a new evaluation, `K` abort), a build the BUILD group (`R` re-queue, `K` abort, `S` smart retry: the healer reads the log, classifies the failure and re-queues it only for an infrastructure failure; its log streams into the output pane by itself, so there is no log read), an exec job (a lit guest moon: the program `gradient run` launched on an exec worker, hoverable and listed like any body) the EXEC JOB group (`I` show, `V` the whole log, `K` cancel, `S` smart retry the same way), its log tailed into the output pane like a build's every Gradient worker the WORKER group (`I` metrics, `V` check connection) and the server the SERVER group (`I` status, `V` the registered workers, `S` storage, `T` the admin tasks at once; behind ARMED `P` pauses dispatch (instance drain on), `R` resumes it, `Z` runs a garbage collection, `X` restarts the server pod) and the HEAL group, the smart-retry healer that watches failed builds and exec jobs and re-queues the ones a known infrastructure signature explains (`H` its status, `U` its rules and blacklist, `D` its recent decisions; behind ARMED `O` pauses it into observe mode, where it only says what it would retry, and `N` resumes it live), each run by the Gradient CLI on the control server's host with its own saved login, the reads at once and the changes behind ARMED; a kind the server has no controls for yet says `no actions yet`, the jobs on the highlighted node (a drawn tile each: the state's glyph in its colour, the job's id, state and elapsed time, an elapsed bar against the longest job in sight (at least an hour), a pip when the fleet feed names a build the view knows, and the whole name wrapped with what the job builds or does; a tile lights under the pointer and the server's selected one is outlined; every drawn glyph on a card (a bar, a pip, a tile, a badge, a dot, the caption) and every job tile gets a hover box after a third of a second: a few short lines with the facts behind it (the host behind a pool tile, the job behind a pip, the build behind a build pip, the slot's owner and the gate's numbers, the queue's jobs, the names fetched from a source), drawn beside the panel so it never covers the controls, put once and left there while the glyph stays put, and kept within reach: it stays while the pointer is on it, while the pointer crosses from the glyph toward it, and for half a second after the pointer leaves the glyph, the box or that corridor, so the pointer can get to its copy glyph; the tile under the keyboard cursor shows its box the same way; a clipboard glyph on every card copies the body's id (the build's, the evaluation's, the exec job's, the worker's, a host's or cache's name, the slurm job's id with its whole name), two on the output pane copy its whole text or the page in view (the tail of a followed log), one in the confirm box copies the command the control runs, and a click on a hover box copies its lines; the glyph flashes green with a check mark once copied, and `y` copies the shown card's id; a click, or Up/Down and Enter, selects the job on the server and follows that build, so its card, controls and log stream show; the selected job gets a card under the tiles: state, place, user, what it builds, its activity, its log's size) and the server's trouble; the key hints sit under the title. Nothing runs on one press. A control's key (or its button) arms it: the server answers with its own confirm text and the exact command the second press runs, and the panel shows both in a confirm box with a countdown. A control that changes nothing (`mutates` false, no text line) runs on the first press: its arm's answer sends the fire, with no confirm box. The same key again, the FIRE button, or Enter in the reason line fires it within the window; `Esc`, CANCEL or another control's key drops it. `a` toggles ARMED; a control that changes something stays disabled (with the reason as its tooltip) while ARMED is off or nothing fitting is selected. The server's refusals and the fire's acknowledgement appear as a notice line. The fired control's outcome sits right under its button: `running… N s` while the server works (the state is polled every second meanwhile), then the server's `RESULT` line for it (red when it failed); a refusal, or a key pressed on a control the server holds back, puts the server's words there at once. Each of these also joins the feed. The panel is as tall as its content, at most the window's height above the fleet band, and as wide as it was last dragged: its left edge is a handle (the cursor turns into a horizontal arrow; a pull to the left widens it) from 220 px up to six tenths of the window, remembered between runs in `user://gradjoeng.cfg`; taller content scrolls (the mouse wheel, PageUp/PageDown, Home/End), the confirm box of an arm and the outcome of a fire scroll into view by themselves, every line wraps at the panel's width, a button clips its caption (the whole text in its tooltip) and an outcome shows at most three lines: the whole answer lands in the output pane under the controls (`GET /control/result?control=<id>&target=<target>`, the server's full text of that answer), a scrolled box with a caption row (a state tile, the name, the line count, the copy buttons and a follow toggle) that `[` and `]` page; the box follows the newest line while the toggle is lit, scrolling up (the wheel, `[`, a page up) holds the view and switches the toggle off, scrolling back to the bottom (the wheel, `]` to the end) switches it on again, as does `\` or a click on the toggle; a held view stays put as lines come in, even once the log is past the 64 KiB the pane lays out and every poll cuts older lines above it (the box moves up by exactly their height). The same pane follows a highlighted build's log while the panel shows: without a fleet feed straight from the API (`POST api/v1/builds/{build}/log`, the whole log so far and then every chunk as it lands); with one, the bridge that serves the fleet feed tails it (`GET /log/build/<uuid>?since=N` on the feed's base, answering `{kind, id, from, cursor, text, truncated, done, error, lines}`; the console's bearer goes along) and the pane shows it as it grows, live, then done or failed; a fired control's answer takes the pane until the highlight moves. `i` on a fleet host inspects its worker pod, and the facts under the panel's header then carry the server's lines under `inspected <time>:` (the pod's phase and readiness, restarts, age, node, image, nix-daemon probe and newest event).

`GET /control/state` answers JSON like:

```json
{
  "armed": true, "armed_for": 170.0, "cluster": "lab",
  "hold": false, "hold_mismatch": false, "busy": null, "action": "", "result": "",
  "selected": {"kind": "node", "id": "node-1", "name": "node-1", "role": "", "node": "node-1", "job": ""},
  "nodes": [{"name": "node-1", "state": "idle", "reason": "none", "partition": "batch"}],
  "jobs": [{"id": "42", "partition": "batch", "state": "RUNNING", "elapsed": "1:00", "node": "node-1", "name": "job", "user": "ci"}],
  "groups": [{"id": "fleet", "title": "FLEET", "lines": ["1 nodes: 1 idle", "1 running · 0 pending"],
              "controls": [{"id": "drain", "key": "D", "label": "drain node", "needs": "node", "two_press": false, "mutates": true,
                            "reason": true, "elevated": false, "enabled": true, "hint": "", "armed_left": 0.0}]}],
  "results": [{"seq": 1, "at": "11:00PM", "text": "ARMED on for 180 s"}], "log_seq": 1,
  "inspections": {"node-1": {"node": "node-1", "at": "10:58PM", "ok": true, "summary": "✓ node-1: Running · 0 restarts · 3h 2m · has nix-daemon",
                             "lines": ["pod w-node-1: Running · ready · 0 restarts · 3h 2m", "has nix-daemon"]}},
  "poll_error": ""
}
```

`selected` is the one body the server holds (a node, a job, a worker, an evaluation or a build): every select replaces it, so nothing is ever selected alongside anything else; the console selects the highlighted body itself before an action that needs it, and a card's SELECTED badge or a job row's marker shows what the server holds. `armed_for` counts the toggle's seconds down; `groups` carry the controls with the key each one answers to (one the console binds itself, see the key table, is dropped: the control keeps its button), what it `needs` selected (`node`, `job` or nothing), whether the server arms it on a first press and runs it on a second (`two_press`), whether it changes anything (`mutates`, needs ARMED), whether its fire carries a `reason` (with `prompt`, the text line asks for that instead: a number of nodes, minutes of hold), and whether it may run now (`enabled`, else `hint` says why not); a group's `kind` (`moon` when absent, `worker`, `evaluation`, `build`) says which body's controls they are and a worker group's `role` (`dispatcher`, `exec_host`) which workers; `needs` may also be `partition` or `exec_host` for those; `selected` may carry the worker the server holds (`kind`, `id`, `name`, `role`); `results` are the newest log lines, each with its `seq` (`log_seq` is the newest); `inspections` hold the newest inspect of each host (`at`, `ok`, `summary`, `lines`); `heal`, when the server runs a smart-retry healer, carries its numbers: `enabled`, `mode` (`live` or `observe`), `present` (whether its state exists), `budget` (`used`, `per_hour`, `left`), `breaker` (`open`, `until` as unix seconds, `consecutive`, `threshold`), `counts` for the hour (`retried`, `skipped`, `noted`, `denied`), `pass_age` (seconds since its last pass), `pass_error`, `watch` (retries it still watches), `rules`, `deny`, `busy` (the smart retry running now), `decisions` (the newest, oldest first: `kind`, `id`, `name`, `verdict`, `sig`, `action`, `why`, `at`, `by`) and `verdicts` by `<kind>:<id>` (`verdict`, `action`, `sig`, `at`; a build by its derivation build id, an exec job by its id). A merge queue is selected by its repository (`kind` `queue`, `id` `owner/name`, `name` its label) with the entry the operator picked on its lane (`pr`, `title`, `state`, `position`); the answer and `selected` carry `pr`. `autovon`, when the server serves AUTOVON, describes those controls: `enabled`, `repo` and `branch` (the queue held), `repos` (the ones it may target), `paused`, `busy`, `target` (the picked entry: `number`, `title`, `state`, `position`), `plan` (the direct merge read for it: `ready`, `resolving`, `error`, `verb`, `admin`, `changes`, `merge`, `mss`, `review`, `base`, `head`), `last` (the newest bump-log line) and `log` (its tail); a control's `elevated` marks the direct merge, and the group's labels name the picked entry. Unknown fields are ignored.

## Resolve view

`!` (or the lifebuoy left of the settings gear) opens the resolve view: what is wrong right now,
and what can be done about it. The mark in the chrome is a lifebuoy while nothing is wrong; with
findings it wears their count in the worst one's colour (red, amber, steel).

At the left stand the findings, the worst first: a glyph for the kind, two words, the body it
is about and how long it has stood. A finding is the present state, never an average: it is
there while the feeds show it and gone on the first snapshot that does not. Beside the list the
picked finding's evidence, a bar and a number a row, and the levers that answer it.

| Finding | Read from | Shown when |
|---|---|---|
| feed stale, feed silent | the fleet feed's `stale` word, the poll itself | the feed says its snapshot is old, or has not answered for 30 s (every other finding is then old news) |
| builds stuck | the worker list (`assigned_jobs`), the feed's `topology.dispatchers` and `jobs`; or `triage.orphans` | a worker that hands its builds to a pool holds some while the pool has no job, running or pending, for 3 minutes |
| pod not up | `triage.pods` | the control server names a pod that should run and does not, with its reason |
| pool short | the feed's `jobs` (`reason`, `wait_s`, `cpus`), `nodes` and `scaling` | jobs have waited on nodes for 2 minutes and the pool's free cpus do not hold them; bad at the pool's ceiling or after 30 minutes |
| store full, cache full, disk full | `triage.stores`, a host's `disk_pct` | 85 % used; bad from 95 % |
| breaker open, budget spent, retry burst | the feed's `healer` | the breaker is open, the hour's retries are spent, or 5 retries fell within 10 minutes |
| hosts out | the feed's `nodes` and `scaling` | hosts of a pool are down, or drained without the pool's scaler having asked for fewer (nodes a scaler drains on its way down are no fault) |
| failures | the feed's `evaluations` | 4 evaluations failed within 15 minutes |

`triage` is what a control server sees and the feed does not (`orphans`: rows of `{worker,
name, builds, since_s, evaluations}`; `pods`: `{name, role, phase, reason, since_s, restarts}`;
`stores`: `{name, kind, used_pct, free_gb}`). Without it those findings are not made; the
others need only the feed.

Beneath stand all the levers, a column a group: the ones that only look, the ones with a way
back, the ones without. A lever wears a mark for who may pull it (an eye: it only looks; a
lock: nobody; one figure: the person at the console; a figure and a spark: an assistant too,
on that person's word), and while it cannot be pulled a chip says what it needs. A lever is
never hidden.

### Levers

Enter, or a click, pulls a lever. The console never acts on a cluster itself: a lever is a
request to the control server (`--control-url`), and what it may do there is the server's to
say. A lever that only looks is asked at once and its answer shown (an evaluation's failing
builds, each with its error line; why a pool's jobs wait; a pod's events). A lever that changes
anything opens a sheet and goes in four steps, none of which can be skipped:

1. a reason is typed, and where the lever has them its number and its minutes are set (and
   the body it acts on is chosen among the ones there are);
2. the server previews it: what it will do, in a few lines, the command it stands for, what
   is lost, the way back, when it ends by itself, what it costs; nothing has happened yet;
3. it is confirmed as the lever asks: a press for a small thing, enter held for a second for
   one with a way back, the target's name typed out for one without;
4. the server's answer is shown, with the way back as a button where there is one.

The last page (`tab`, `3`) is the log: what stands now (a pinned minimum, a held node), each
with the time it has left and its way back; what was pulled, when, by whom and why; and what
is live on the instance, each change with whether a rollback is registered and proved for it
(a change without one says `no rollback registered`, and no rollback is made up for it).

| Lever | Group | Acts on | Confirmed by |
|---|---|---|---|
| failing builds, why jobs wait, inspect node, pod events, healer log, storage use, feed health, live changes | look | | |
| retry build, re-run evaluation | way back | a build, an evaluation | a press |
| drain worker, hold node, pin pool minimum, exec host on, pause healer, planner advisory, planner inputs | way back | a worker, a node, a pool (nodes, minutes), an exec host | enter held |
| abort evaluation, release held builds, restart worker, collect garbage, roll back change | no way back | an evaluation, a worker, a live change | the name typed |

A change carries who sits at the console (`--operator`) and, when the server wants one, a key
(`--dispatch-key-file`, sent as the `X-Dispatch-Key` header; the console keeps the file's path,
never the key). Without a name, a key the server wants, or with `--view-only`, the levers that
change anything stay off and say so.

The control server's side of it:

- `GET /control/resolve`: `{levers, mode, cluster, key, operator, triage, audit, standing,
  changes}`. `levers`: rows of `{id, level, enabled, needs, bounds}`: `level` is `off`,
  `operator-only` or `operator+assistant` (the mark on the lever); `needs` says what is missing
  when it cannot run at all (a backend, a registered rollback); `bounds` are `{low, high,
  default}` for its number and `{minutes, minutes_most}` for its time limit. A lever the
  server does not name is shown as wanting its backend. `mode` is `live` or `dry-run` (a
  server that only says what it would do). `audit`: the newest pulls, rows of `{seq, at, by,
  lever, target, reason, outcome, text, undo}`. `standing`: what is held now, rows of `{lever,
  target, until, by}`. `changes`: what is live, rows of `{id, what, at, by, rollback:
  {registered, proved_at}}`.
- `POST /control/resolve/read {lever, target, by}` answers `{ok, lines}`.
- `POST /control/resolve/preview {lever, target: {kind, id, name}, reason, by, value?,
  minutes?, undo?}` answers `{token, will: [lines], runs, loses, undo, ends_in, cost_per_hour,
  confirm, phrase, expires_in}` and changes nothing.
- `POST /control/resolve/apply {token, by, reason, typed}` runs what that token previewed,
  once, while the preview is good: `{ok, outcome, lines, undo}`.

A refusal is `{error}` with a 4xx status. The lever ids are the ones in
`src/model/resolve_levers.gd`.

### Planner inputs

`#` opens the resolve view on its second page (`tab`, `2`): the node planner's inputs, as the
planner's server lists them. Each is a row: a mark for where its value comes from (a ring: its
default; a disc: an override; a diamond: staged here and not applied), its name in two or
three words, and its control by kind: a switch, chips, or a stepper whose track wears a notch
at the default (a range of more than a few hundred runs on a logarithmic track). A small
arrow at a row's end takes the input back to its default. The row under the cursor says at
the foot what the input means, or who overrode it, when and why. Inputs somebody else owns
(the node group, the cluster's scaler) stand beneath with their owner and cannot be changed.

A change is only staged. The dry run at the right answers for what is staged, a moment after
each change: for the pool and for the workers, the dollars an hour, the horizon (the seconds
within which the planned nodes finish the work at hand) and the nodes of each type, a tile
each (kept, added, released), as they are and as they would be. The planner has no estimate of
a job's wait, so none is shown: the horizon and the nodes still to boot are what it knows.
Nothing is applied before a reason is typed and enter is held; `ctrl+z` stages the undoing of
this operator's own last change (it too is applied only on confirmation), `c` clears what is
staged. Beneath the dry run stands the change log: what was changed, from what to what, by
whom and why.

In the head of the view, on every page, stands the planner's switch: `ACTING` or `ADVISORY`.
A click on it (or `k`) opens the lever that turns every acting input off at once, so the
planner only advises and the scalers get their own bounds back; from `ADVISORY` the same
click is its way back.

The control server's side of it (it passes the planner's own API on, and keeps its key):

- `GET /control/solver/inputs`: `{revision, plan_every_secs, persisted, inputs}`; an input is
  `{name, scope, group, meaning, unit, type, min, max, choices, value, default, source,
  changed_by, changed_at, reason, live, owner}` with `type` one of `number`, `integer`,
  `boolean`, `enum`, `source` `default` or `override`, and `group` one of `acting`,
  `objective`, `budget`, `floor`, `pool`, `base`, `sizes`, `solver`. A change names an input
  `name`, or `name@scope` for one that is per architecture.
- `POST /control/solver/dry-run {changes}`: `{valid, rejected, based_on, now, would}`, `now`
  and `would` each `{pool, workers}`, a plan `{rate_per_hour, horizon_secs, nodes,
  unplaced_jobs, ceiling_binds, types: [{instance_type, existing, keep, add, release}]}`.
  It changes nothing.
- `GET /control/solver/log`: `{entries}`, newest first: `{revision, at, operator, reason,
  kind, changes: [{name, scope, from, to, from_source}]}`.
- An apply is the lever `solver-inputs` of the resolve view (`preview` with `changes` and
  `expect_revision`, then `apply`), and the switch is the lever `solver-kill-switch`: both
  carry the operator, the reason and the key, and both leave their line in the log.

A server without these routes shows the page as wanting them, and the switch as unknown.

`--demo` makes its incidents up (a worker holding builds, a pod that does not start, a store
that fills), lists a planner's inputs of its own with a toy plan behind the dry run, and answers the levers itself, as a server in `dry-run` would: every step can be
walked through, the log fills, and nothing exists to be changed.
