# Download the tailwind binary again

Slug: download-the-tailwind-binary-again
Model: not applicable — the request is the whole contract
Acceptance:

## Feasibility

- none

## Source comparison

- addressed: the request below is the whole contract, quoted unchanged.

## Request

### download-the-tailwind-binary-again
Depends-on: kogen-build/562c617d-a94e-43b7-b66f-7b3bbdaa1ba5

This change repairs setup: tailwind 0.4.1 can no longer download its binary.

### Problem

Setup fails on unchanged main during `mix assets.setup`: the locked `tailwind` package (0.4.1) limits the TLS certificate chain to a depth of 2, so the download of the Tailwind CSS binary stops with max_path_length_reached. `tailwind` 0.5.3 removes that limit.

The repository's own `make ci` also fails on unchanged main: `mix hex.audit` reports advisory EEF-CVE-2026-155482 for the locked `mint` 1.12.1. `mint` 1.12.2 fixes it. No other locked package is reported.

### Need

- In `mix.exs`, raise the `tailwind` requirement from ~> 0.3 to `~> 0.5.3`, keeping `runtime: Mix.env() == :dev` on that entry.
- Before running setup or checks, regenerate `mix.lock` with `mix deps.update tailwind mint`, using the same `MIX_ARCHIVES` and `mise exec` prefix as the setup commands. Do not edit `mix.lock` by hand. `tailwind` moves from 0.4.1 to 0.5.3 or a newer 0.5.x release, and `mint` moves from 1.12.1 to 1.12.2 or a newer 1.x release. These two are the only dependency updates.
- Unchanged: every dependency other than `tailwind` and `mint`, the Tailwind CSS binary version in `config/config.exs`, mix aliases, application code and tests.
- Earlier Intents are history and are not edited; the unit tests stay green.

### Acceptance

Each command runs from the repository root with no network call, fails on unchanged main and passes after the change. Setup passing is proven by the Build's own setup run on the candidate.

- `mix.exs` requires `tailwind` `~> 0.5.3`:

```sh
grep -qF '{:tailwind, "~> 0.5.3", runtime: Mix.env() == :dev}' mix.exs
```

- `mix.lock` locks `tailwind` at 0.5.3 or a newer 0.5.x release:

```sh
grep -qE '^[[:space:]]*"tailwind": [{]:hex, :tailwind, "0\.5\.([3-9]|[1-9][0-9]+)",' mix.lock
```

- `mix.lock` locks `mint` at 1.12.2 or a newer 1.x release:

```sh
grep -qE '^[[:space:]]*"mint": [{]:hex, :mint, "1\.(12\.([2-9]|[1-9][0-9]+)|(1[3-9]|[2-9][0-9])\.[0-9]+)",' mix.lock
```


Landed prerequisites:
kogen-build/562c617d-a94e-43b7-b66f-7b3bbdaa1ba5 8849e92eea64e02005483d69a20015845bc8b335
