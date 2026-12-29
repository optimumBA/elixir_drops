# Raise kogen credo to version 0 2

Slug: raise-kogen-credo-to-version-0-2
Model: not applicable — the request is the whole contract
Acceptance:

## Feasibility

- none

## Source comparison

- addressed: the request below is the whole contract, quoted unchanged.

## Request

### raise-kogen-credo-to-version-0-2
Depends-on: download-the-tailwind-binary-again

### Problem

ElixirDrops locks `kogen_credo` 0.1.0. Version 0.2.0 is published on Hex with the current shared lint rules, so the rules fixed and added since 0.1.0 do not run here.

### Need

- In `mix.exs`, raise the `kogen_credo` requirement from ~> 0.1.0 to `~> 0.2.0`, keeping `only: :test, runtime: false`, and regenerate `mix.lock` with `mix deps.update kogen_credo`, using the same `MIX_ARCHIVES` and `mise exec` prefix as the setup commands. Do not edit `mix.lock` by hand.
- Repair in the code or tests every finding that `mix credo --strict` reports after the update.
- Add no `credo:disable` comment and no new silencing or exclusion in the Credo configuration. A rule that 0.2.0 no longer ships or has renamed is updated in the configuration to match.
- 0.2.0 reports `example.com` as the production default of `PHX_HOST` in `config/runtime.exs`. Make that default `elixirdrops.net`. Do not switch to `System.fetch_env!/1`: it would need an edit to an earlier Intent's test driver.
- Unchanged: what the application does when `PHX_HOST` is set, and every other dependency. Earlier Intents are history and are not edited; the unit tests stay green.

### Acceptance

Each command runs from the repository root with no network call, fails on unchanged main and passes after the change.

- `mix.exs` requires `kogen_credo` `~> 0.2.0`:

```sh
grep -qF '{:kogen_credo, "~> 0.2.0", only: :test, runtime: false}' mix.exs
```

- `mix.lock` locks `kogen_credo` at a 0.2 release:

```sh
grep -qE '^[[:space:]]*"kogen_credo": [{]:hex, :kogen_credo, "0\.2\.' mix.lock
```
