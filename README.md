# ElixirDrops

This is the Phoenix application behind
[elixirdrops.net](https://elixirdrops.net), a collection of short, practical
Elixir, Phoenix and OTP tips. The repository is published as a
reference for people who want to study or run the application themselves. It
contains the web application and its development workflows, but not production
data, credentials or private campaign records.

> [!NOTE]
> **Open source, closed contribution.** The source code is available under the
> Apache License 2.0. This repository does not accept issues or pull requests and
> is not a public support channel. You are welcome to study the code, fork it and
> adapt it under the license.

## What is included

- Drop publishing, latest-drop discovery, an all-drops archive, search and comments.
- GitHub authentication.
- Markdown rendering and generated social-preview images.
- Sponsor placement measurement and reporting.

## Local setup

### Requirements

- Elixir, Erlang and Node versions from [`.tool-versions`](.tool-versions),
  installed with [mise](https://mise.jdx.dev) or equivalent tools.
- PostgreSQL.

### Start the application

1. Install the required runtimes with `mise install`.
2. Start PostgreSQL.
3. Copy [`.env.sample`](.env.sample) to `.env` and provide the values needed for
   the integrations you want to use.
4. Run `mix setup`.
5. Run `mix phx.server`.
6. Open [localhost:4000](http://localhost:4000).

`mix setup` creates the database, runs the migrations and loads the seeds. No
database dump is distributed with the source, so a first run starts with no
Drops and no user accounts; sign in through GitHub and create your own.

GitHub OAuth and object storage are required for their corresponding production
features. Local development that does not exercise those integrations can leave
their sample values unset.

With `mix phx.server` running, Tidewave serves MCP over SSE directly at
`http://localhost:4000/tidewave/mcp` (no proxy needed). For example, in Claude
Code:

```sh
claude mcp add --transport sse tidewave http://localhost:4000/tidewave/mcp
```

## Checks

Run the complete project gate before committing:

```sh
make ci
```

The gate uses the PostgreSQL server that answers on localhost at `PGPORT` (5432
when unset). When none answers, it starts a throwaway server for the run and
removes it afterwards, which needs PostgreSQL installed with `pg_config` on
`PATH`.

The test environment uses published OptimumCredo 0.5.x and KogenCredo 0.1.x
packages. `.credo.exs` selects the project’s review conventions and generated-code
integrity checks. On a fresh checkout, run `MIX_ENV=test mix deps.get` and `MIX_ENV=test mix assets.setup` before the gate. The latter installs the pinned formatter and plugin from the asset lockfile.

For a coverage report, run `mix coveralls` or `mix coveralls.html`. Generate the
Elixir documentation with `mix docs --formatter html --open`.

## Behavioral specification

[spec/README.md](spec/README.md) owns the whole-app behavior contract, coverage map
and differences from the implementation. [quint/README.md](quint/README.md) links
the executable models for identity, content, discovery, delivery, HTTP and sponsors.
For spec/behavior changes, install the pinned checker with
`npm ci --prefix quint --ignore-scripts` and run `make spec` alongside the appropriate
application checks. The model gate requires no database or live integrations.

## Operations documentation

- [Shared page events](docs/live-page-events.md) describes feed/notification hooks and resumed-socket verification.
- [Screenshot completion](docs/screenshot-delivery.md) covers delayed completion, stale-result checks and recovery.
- [Sponsor tracking and reporting](docs/sponsor-tracking.md) explains what is
  measured, how QA traffic is excluded and how delivery reports are produced.
- [UI design system](docs/ui-design-system.md) defines the shared menu, type,
  color, contrast, focus, code-surface and reduced-motion roles.
- [Search and archive pages](docs/seo.md) describes the complete HTML archive,
  Markdown equivalents, canonical metadata and sitemap lifecycle.

These documents describe the implementation and verification procedures. They
do not authorize access to the hosted service or changes to its production
infrastructure.

## License and product identity

The source code is licensed under the [Apache License 2.0](LICENSE). The license
does not grant permission to operate a modified service as ElixirDrops.

Forks and public deployments must use their own name, logo, visual identity,
domain, content, credentials and data. The ElixirDrops name, logo and associated
brand assets are not licensed under Apache-2.0. You may refer to ElixirDrops only
as reasonably necessary to describe the origin of the software. See
[Product identity](BRANDING.md) for the exact boundary.

## Project map

- `lib/` contains the application and web code.
- `assets/` contains browser code and styles.
- `priv/` contains migrations and static files.
- `test/` contains automated checks and support code.
- `config/` contains compile-time and runtime configuration.
- `docs/` contains maintained operational documentation.
- `spec/` owns the behavioral contract, coverage and verification evidence.
- `quint/` owns executable models and their pinned tooling.
- `scripts/` owns the reproducible model-checking workflow.
