# Backfill drop tags

Slug: backfill-drop-tags
Model: not applicable — the request is the whole contract
Acceptance:

## Feasibility

- none

## Source comparison

- addressed: the request below is the whole contract, quoted unchanged.

## Request

### backfill-drop-tags
Depends-on: download-the-tailwind-binary-again

### Problem

On main (`e35a230`), `tags` on `drops` defaults to empty with no backfill, so existing Drops stay untagged and `GET /tags/:tag` returns `404`. New Drops use free-text `ElixirDrops.DropTags` with no fixed topic list. Deploy runs `ElixirDrops.Release.migrate/0` (`lib/elixir_drops/release.ex`).

### Need

1. Add one migration `priv/repo/migrations/*_backfill_drop_tags.exs` (`ElixirDrops.Repo.Migrations.BackfillDropTags`, version > `20261226180936`) run by `Release.migrate/0`.
   - Freeze the 10-topic list and matcher (`topics/0`, `tags_for/2`) inside the migration; add no `lib/` module and reference no other `ElixirDrops.*` module.
   - `topics/0` returns these ordered tag-and-keywords tuples (each tag passes `ElixirDrops.DropTags.valid?/1`):

```text
--- TOPICS START ---
liveview: assign_async, assign_new, heex, live_component, live_view, livecomponent, liveview, on_mount, phx-change, send_update, start_async, temporary_assigns
oban: oban
credo: credo, kogencredo, optimumcredo
ecto: changeset, changesets, ecto, foreign_key_constraint, postgres, postgresql, prepare_changes, repo.preload, repo.stream, repo.update
phoenix: gettext, phoenix, phx.gen, phx.tools, plug, swoosh, verified routes
otp: beam, elixir ports, ets, flame, genserver, otp, persistent_term, port.open, supervisor, sys.get_state, task.async, trap_exit, trapping exits
testing: async tests, capture_io, capture_log, captureio, doctest, doctests, ex_unit, exunit, flaky tests, mox, on_exit, playwright, refute_has, req.test, sql.sandbox, wallaby
deployment: appsignal, ci/cd, compile_env, docker, elixir release, elixir releases, fly.io, github actions, mix release, optimum_gen_infra, runtime.exs
tooling: cursor rules, dbg, dialyzer, hex package, hex server, hexdocs, interactive shell, mcp, mix aliases, mix xref, mix.env, tidewave
elixir: access.filter, access.key, bitstrings, decimal, defguard, defmacro, defprotocol, enum.sort, external_resource, file.stream, integer.parse, iodata, memoization, opaque, pattern matching, string.downcase, struct!, sub-binaries, system.cmd, tap/2, to_existing_atom, typespec, with_diagnostics
--- TOPICS END ---
```

   - `tags_for/2` (title, body): treat `nil` as `""`; compile each keyword regex with `"i"` as `(?<![a-z0-9])` + `Regex.escape(kw)` + `(?![a-z0-9])` (no adjacent ASCII letter of either case or digit); match title then body in `topics/0` order, dedup keeping first, keep first 3, empty on no match.
   - Use raw `"drops"` queries via `repo()` (`lib/elixir_drops/repo.ex`): select `id`, `title`, `body` where `tags` is empty; when `tags_for(title, body)` is non-empty, update only `tags` guarded by `id` and empty `tags`, ignoring a 0-row update on concurrent edits.
   - Tagged Drops stay untouched, unmatched stay untagged, zero deletes, other columns unchanged, second `up/0` changes nothing. Updating `tags` fires `update_drops_search_vector_trigger` (`20250719101229_add_search_to_drops.exs`, `20261226133318_add_tags_to_drops.exs`), refreshing `search_vector` (`title` A, `body`+`tags` B). `down/0` returns `:ok` (`mix ecto.rollback --all` and `Release.rollback/2` clear no author tags).

2. After backfill: `GET /tags/:tag` for published Drops (`completed`/`skipped` screenshot) returns `200` newest-first with `/d/:short_id/:slug` links and self-canonical (`404` when absent); Drop pages show `/tags/:tag` chips when tagged; `Drops.list_drops/2` searches backfilled tags; `Drops.list_published_tags/0` and `SitemapTags.topic_urls/0` reflect active topics.
   - Unchanged: create/edit keeps free-text validation, no auto-tagging, no model call, no lint config edits. Earlier Intents are history; unit tests stay green.
   - Build checks: add `test/elixir_drops/integration/backfill_drop_tags_migration_test.exs` covering `topics/0`, `tags_for/2`, `DropTags.valid?/1`, running `up/0` twice (untagged, tagged, unmatched, unpublished), search, `GET /tags/:tag`, and `down/0`; `mix compile --warnings-as-errors`, `make ci`, `make spec` pass.

### Acceptance

Both fail on main (no `*_backfill_drop_tags.exs`) and pass after from repo root without a DB.

1. Self-contained post-slug migration exists with no other `ElixirDrops.*` refs or deletes:

```sh
m=$(find priv/repo/migrations -maxdepth 1 -name '*_backfill_drop_tags.exs' | sort | tail -n1) && h='^defmodule ElixirDrops\.Repo\.Migrations\.BackfillDropTags do$' && test -n "$m" && test "$(basename "$m" | cut -d_ -f1)" -gt 20261226180936 && grep -q "$h" "$m" && grep -q 'def up' "$m" && grep -q 'def down' "$m" && ! grep -v "$h" "$m" | grep -q 'ElixirDrops\.' && ! grep -qiE 'delete_all|delete from' "$m"
```

2. Frozen matcher matches the 10-topic rule:

```sh
m=$(find priv/repo/migrations -maxdepth 1 -name '*_backfill_drop_tags.exs' | sort | tail -n1) && test -n "$m" && M="$m" MIX_ENV=test MIX_ARCHIVES="${MIX_ARCHIVES:-${MIX_HOME:-$HOME/.mix}/archives-otp27}" mise exec -- mix run --no-start -e '
Code.require_file(System.fetch_env!("M"))
alias ElixirDrops.Repo.Migrations.BackfillDropTags, as: T
ts = T.topics()
~w(liveview oban credo ecto phoenix otp testing deployment tooling elixir) = Enum.map(ts, &elem(&1, 0))
true = Enum.all?(ts, fn {t, k} -> ElixirDrops.DropTags.valid?(t) and k != [] end)
["ecto"] = T.tags_for("ecto\x27s foreign_key_constraint/3", "Repo.update_all/3 PostgreSQL")
["elixir", "liveview", "oban"] = T.tags_for("Use iodata", "LiveView Oban Credo Ecto Phoenix")
["liveview", "phoenix", "ecto"] = T.tags_for("LiveView Phoenix", "LiveView Ecto GenServer")
["otp", "testing", "deployment"] = T.tags_for("Trapping exits GenServer", "ExUnit GitHub Actions")
["credo", "tooling"] = T.tags_for("OptimumCredo", "mix xref")
[] = T.tags_for("Vector selector MYEcto desktop assets", "plugin process")
[] = T.tags_for("Admit when wrong", "Short note")
[] = T.tags_for(nil, nil)
'
```
