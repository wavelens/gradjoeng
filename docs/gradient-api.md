# What is read from Gradient

## Live Data

With `--url`, Gradjöng reads these routes. All of them are in stock upstream [Gradient](https://github.com/wavelens/gradient); none needs the greydient fork:

- `api/v1/metrics/events`: event stream
- `api/v1/board/workers`: connected workers, their names, the proxy that added them and worker color by CPU load (green-blue-red, unstable at 90%+)
- `api/v1/board/network`: average worker throughput (`UTIL`)
- `api/v1/board/jobs/dispatched` and `api/v1/board/jobs/pending`: names of evaluations and exec jobs, the evaluation of a build job or an upload and the evaluations that are still active
- `api/v1/caches`: caches of the key owner, idle ones included
- `api/v1/builds/{build}/log` (`POST`): the highlighted build's log, streamed as NDJSON while it runs (a connection with a fleet feed reads it through the feed's bridge instead, below)

## API Key

Set up live view with an API key. Create the key as a Gradient superuser in `Settings -> API Keys`. Set `readSuperuser` on the key and leave out any project or cache pin. Without this permission, Gradjöng can't read the event stream. All Gradjöng requests are read requests, so the key doesn't need `writeSuperuser`. To see the name of a cache, the key needs `viewCache` and the key owner needs membership in that cache. Gradjöng shows other caches by ID. API keys get a single check at startup. Rejected keys make Gradjöng exit and print the missing permissions.

Gradjöng can display cache and protocol traffic only for the connected instance when several server instances run.
