# Report why make ci cannot reach the database

Slug: repair-main-27bc9895
Model: not applicable — a single fail-fast step with no meaningful state
Acceptance:
- .kogen/intents/repair-main-27bc9895/acceptance.feature
- features/steps/repair-main-27bc9895__database.js

Before approving: no code defect was found. Commit `27bc98950066ca27a4e6e531828741e1b18230f8` passed `compile`, `make-ci` and `spec` when a later Build ran them as its baseline. If a green `main` is all that is needed, reject this Intent. It does not prevent a database failure. It only makes the next one say why.

Reported failure in `optimumBA/elixir_drops` on `main`, commit `27bc98950066ca27a4e6e531828741e1b18230f8`:

`MIX_ARCHIVES="${MIX_ARCHIVES:-${MIX_HOME:-$HOME/.mix}/archives-otp27}" mise exec -- make ci`

```
(stdlib 6.2.1) gen_statem.erl:3737: :gen_statem.loop_state_callback/11
    (stdlib 6.2.1) proc_lib.erl:329: :proc_lib.init_p_do_apply/3
Process Label: "db_conn_1"
Queue: [internal: {:connect, :init}]
Postponed: []
State: Postgrex.Protocol
Callback mode: :handle_event_function, state_enter: false
** (Mix) The database for ElixirDrops.Repo couldn't be created: killed
make: *** [ci] Error 1

exit 2
```

The output is cut off before the `failed to connect:` line, so the reason PostgreSQL could not be reached is not known.

Outcome: `make ci` creates the test database right after the compile step, with `MIX_ENV=test mix ecto.create --quiet`. If that fails, `make ci` stops there with a nonzero status, prints the command's output and then repeats the last `failed to connect:` line, so it survives a truncated log. When the database is reachable, the other steps run as before. Add the new step to the CI step list in `context/development.md`.

## Decisions
- Every declared check passes on `main`; this change keeps every existing check and its settings. (evidence: Makefile) (source: request)
- Because the reported commit already passed its checks, the repair is limited to making a database connection failure name its cause. (assumption: the caller wants this diagnostic rather than no change) (source: request)
- The database step lives in the `ci` target of the `Makefile`, after compile, so it fails before the long `mix ci` gate. (evidence: Makefile; mix.exs) (source: request)
- `config/test.exs` keeps its connection settings. (evidence: config/test.exs) (source: request)

## Source comparison
- Request "Repair the repository so every declared check passes on `main`": no failing code was found, so the delivered change is diagnostic only. The configured checks remain the proof that they pass.
- Request values (commit, repository, branch, command, output and exit status): stated unchanged above.

## Tests
- A failed database creation stops `make ci` before `mix ci` and ends with the connection cause: the scenario in acceptance.feature (scenario)
- A reachable database leaves the rest of the gate passing: the configured `make-ci` check (existing)

## Feasibility
- none
