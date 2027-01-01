# Start PostgreSQL in make ci when none answers

Slug: repair-main-ab17ec71
Model: not applicable — the change has no product state; it starts and stops a server around the gate
Acceptance:
- .kogen/intents/repair-main-ab17ec71/acceptance.feature
- features/steps/repair-main-ab17ec71__ci.js

Commit `ab17ec7187880f18c3eb8c2b2ef1a6a43d499e7c` on `optimumBA/elixir_drops` `main` fails the declared `make-ci` check because no PostgreSQL server answers on localhost:5432. After this change `make ci` passes on such a host by running its own server for the duration of the run.

The reported command and output:

- `MIX_ARCHIVES="${MIX_ARCHIVES:-${MIX_HOME:-$HOME/.mix}/archives-otp27}" mise exec -- make ci` (failed):

```
nnect, :init}]
Postponed: []
State: Postgrex.Protocol
Callback mode: :handle_event_function, state_enter: false
** (Mix) The database for ElixirDrops.Repo couldn't be created: killed
12:20:12.405 [error] Postgrex.Protocol (#PID<0.252.0> ("db_conn_1")) failed to connect: ** (DBConnection.ConnectionError) tcp connect (localhost:5432): connection refused - :econnrefused
make: *** [ci] Error 1

exit 2
```

Scope: `Makefile`, a new helper under `scripts/`, and the description of the gate in `context/development.md` and `README.md`. The gate keeps its steps and their order, and no check is removed or weakened. The declared commands in `.kogen/project.yaml`, the application configuration and the protected files stay as they are.

## Decisions
- Repair the repository so every declared check passes on `main`: when nothing answers on localhost at the port in `PGPORT`, or 5432 when it is unset, `make ci` starts a throwaway PostgreSQL for its own run and runs the whole gate against it (decision: D1, round 1) (constraint: the throwaway server has the role `postgres` with password `postgres` and UTF8 encoding) (constraint: the gate's commands get its port in `PGPORT`, a port other than the configured one, so a run never borrows another run's throwaway server) (evidence: Makefile; config/test.exs) (assumption: the failed run found no server on localhost:5432; during shaping one was accepting there, so the failure was not reproduced on the real gate) (source: request)
- When a server answers on that port, `make ci` uses it unchanged and leaves it running; one that answers but refuses the connection still fails the gate with the existing `failed to connect:` report (decision: D2, round 1) (evidence: Makefile) (source: request)
- A throwaway server is stopped and its data folder removed on every exit of `make ci`, including a SIGKILL of its whole process group (decision: D3, round 1) (evidence: Makefile) (source: request)
- How the helper locates the PostgreSQL programs and which available UTF-8 locale it starts them with are left to the Build; the server must start even when the environment sets no locale variable, and a host without PostgreSQL installed still fails the gate (evidence: Makefile) (revises: D4 because the request does not fix how the programs are found or which locale is used) (source: request)
- `PGPORT`, PostgreSQL's own client variable, is the Shaper's choice for how the new helper reads the configured port and hands the throwaway server's port to the gate's commands; the request does not name it (decision: D6, round 2) (evidence: config/test.exs) (source: request)
- The PostgreSQL programs are found through `pg_config --bindir`, and `initdb` and `pg_ctl` run with `LC_ALL=en_US.UTF-8` (decision: D4, round 1) (assumption: a shaping probe on macOS showed the server fails to start with `postmaster became multithreaded during startup` when no locale variable is set; a host without PostgreSQL installed still fails the gate) (source: request)
- `PGPORT`, PostgreSQL's own client variable, is the Shaper's choice for how the new helper reads the configured port and hands the throwaway server's port to the gate's commands; the request does not name it (decision: D5, round 1) (evidence: config/test.exs) (source: request)

## Source comparison
- Addressed: the reported `make ci` failure with `connection refused` on localhost:5432; `ecto.create` now has a server to reach (D1).
- Addressed: every declared check passes on `main`; `compile` and `spec` use no database and are not changed, and `make-ci` is repaired (D1, D2, D3).
- Kept: the `ecto.create` failure report already in `Makefile` (D2).
- Omitted: nothing. The commit, repository, branch, command and output literals are stated above unchanged.

## Tests
- `make ci` with no server runs the whole gate against its own server and removes it: first acceptance scenario (scenario)
- `make ci` with a running server uses it and leaves it running: first acceptance scenario (scenario)
- A failing gate step still fails `make ci` and removes the throwaway server: second acceptance scenario (scenario)
- A killed `make ci` leaves no throwaway server: third acceptance scenario (scenario)

## Proof size
The real gate runs dialyzer and the whole test suite, which does not fit the acceptance step limit. The step file therefore puts a stand-in `mix` first on `PATH` that connects to the real PostgreSQL server the gate provides and records what it reached.

## Feasibility
- none
