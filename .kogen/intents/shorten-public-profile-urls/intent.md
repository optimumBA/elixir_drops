# Use short IDs in public profile URLs

Slug: shorten-public-profile-urls
Model: not applicable — static URL identifier change and schema backfill with no multi-step state machine
Acceptance:
- .kogen/intents/shorten-public-profile-urls/acceptance.feature
- features/steps/shorten-public-profile-urls__run.js
- features/steps/shorten-public-profile-urls__driver/journey_test.exs
- features/steps/shorten-public-profile-urls__driver/attributions_test.exs
- features/steps/shorten-public-profile-urls__driver/seed_pre_cutover.exs
- features/steps/shorten-public-profile-urls__driver/cutover_test.exs
- features/steps/shorten-public-profile-urls__driver/retired_urls_test.exs

Public contributor profile URLs switch from exposing full user UUIDs to using the existing Drop short-ID mechanism (`ElixirDrops.Drops.ShortIdGenerator.generate/0`, 8 characters from its 56-character alphabet) under the `/u/` prefix while keeping the `/drops` and `/comments` tab suffixes. Existing contributors are backfilled with unique, stable short IDs in a reversible migration at cutover, and newly registered contributors receive a unique, stable short ID on creation with collision retry. All app-generated public profile links — Drop cards, Drop detail, Drops and Comments profile tab links, profile search patch URLs, profile navbar return URL, comment and reply attribution, reply parent attribution, and the signed-in account menu — emit `/u/<short_id>`.

This change retires the UUID public profile routes (`live "/u/:user_id"`, `live "/u/:user_id/drops"`, and `live "/u/:user_id/comments"` in `lib/elixir_drops_web/router.ex`) and UUID lookup in `ElixirDrops.Accounts.get_public_user/1` (`lib/elixir_drops/accounts.ex`) with no redirects, aliases, or fallback. Build replaces those routes with `:short_id`, removes UUID fallback in `Accounts.get_public_user/1`, and updates the existing in-scope tests (`test/elixir_drops/accounts_test.exs`, `test/elixir_drops_web/live/profile_live/show_test.exs`) and HTTP specification (`spec/http.md`). Existing `/d/<short-id>` Drop URLs remain unchanged.

## Decisions
- Reuse ElixirDrops.Drops.ShortIdGenerator.generate/0 for users.short_id, stored as a non-null unique string column backfilled for existing users in one reversible migration under priv/repo/migrations/ and assigned on user registration with collision retry while remaining immutable across updates. (decision: D1, round 1) (constraint: users.short_id is non-null and uniquely indexed after backfill) (constraint: existing users receive valid short IDs during migration) (constraint: updating a user does not change short_id) (evidence: lib/elixir_drops/drops/short_id_generator.ex; lib/elixir_drops/drops.ex; lib/elixir_drops/accounts/user.ex; lib/elixir_drops/accounts.ex; priv/repo/migrations/20240712063832_create_users_auth_tables.exs) (source: request)
- Replace the public profile routes /u/:user_id, /u/:user_id/drops, and /u/:user_id/comments with /u/:short_id, /u/:short_id/drops, and /u/:short_id/comments, and look up public profiles solely by short_id with boundary validation in Accounts.get_public_user/1 so former UUID profile URLs, UUID tab URLs, and unknown short IDs return HTTP 404 with no redirect, alias, or fallback. (decision: D2, round 1) (constraint: no redirect, alias, or fallback for UUID profile URLs) (constraint: keep /u/ prefix and /drops and /comments tab suffixes) (constraint: existing /d/:short_id Drop URLs stay unchanged) (evidence: lib/elixir_drops_web/router.ex; lib/elixir_drops/accounts.ex; lib/elixir_drops_web/live/profile_live/show.ex; spec/http.md) (source: request)
- Update all app-generated public profile links (shared contributor_link/1 used by Drop cards, Drop detail, comments, replies, and reply parent attribution; signed-in account menu #view-public-profile-link; and ProfileLive.Show navbar current_url, tab patch links, and Drops search push_patch path) to emit /u/<short_id> URLs. (decision: D3, round 1) (constraint: no app-generated public profile link emits a UUID) (evidence: lib/elixir_drops_web/live/drop_components.ex; lib/elixir_drops_web/live/comment_components.ex; lib/elixir_drops_web/live/profile_live/show.html.heex; lib/elixir_drops_web/live/profile_live/show.ex) (source: request)
- Update the existing unit, LiveView, and HTTP specification coverage tied to UUID profile URLs (test/elixir_drops/accounts_test.exs, test/elixir_drops_web/live/profile_live/show_test.exs, and spec/http.md) for short-ID URLs and retired-UUID 404 behavior without editing protected historical Intent files. (decision: D4, round 1) (constraint: do not edit protected historical files under other Intents or their Acceptance paths) (evidence: test/elixir_drops/accounts_test.exs; test/elixir_drops_web/live/profile_live/show_test.exs; spec/http.md) (source: request)

## Source comparison
- Problem example UUID URL `https://elixirdrops.net/u/f2b5c006-6848-427b-89c0-629c3ba8a3de` and Drop short URL example `https://elixirdrops.net/d/DgH3ELiM`: addressed by reusing `ShortIdGenerator.generate/0` under `/u/<short-id>` and retiring UUID profile URLs with HTTP 404 (D1, D2; Scenarios 1–3).
- Keep `/u/` prefix and existing tab suffixes (`/drops`, `/comments`): addressed in D2 and verified in Scenarios 1 and 2.
- Existing contributors and newly created contributors both have distinct, stable short IDs at cutover: addressed by the reversible backfill migration and registration assignment in D1 and verified in Scenario 2 (`seed_pre_cutover.exs` + `cutover_test.exs`).
- All app-generated public profile links (Drop contributor link, Drops and Comments links, comment and reply attribution, signed-in account menu) open the correct contributor's short URL: addressed in D3 and verified in Scenario 1 (`journey_test.exs` + `attributions_test.exs`).
- Retire UUID profile URL and both UUID tab URLs with HTTP 404 without redirecting, aliases, or fallback; unknown short ID returns 404; existing `/d/<short-id>` URLs still resolve: addressed in D2 and verified in Scenario 3 (`retired_urls_test.exs`).
- Request drafting constraints (`Outcome:` per scenario, no cross-scenario references such as `scenario 1`, and phrasing new files as `create X in <path>`): addressed by three standalone scenarios in `acceptance.feature` with independent observable outcomes and the new migration under `priv/repo/migrations/`.

## Tests
- Public user lookup resolves by short ID and rejects UUIDs and malformed input: update describe "get_public_user/1" in test/elixir_drops/accounts_test.exs (unit)
- User registration assigns a Drop-format short ID and updates preserve it: add tests in test/elixir_drops/accounts_test.exs (integration)
- Public profile LiveView routes, tabs, search patch, and not-found handling use short IDs: update test/elixir_drops_web/live/profile_live/show_test.exs (integration)
- Guest contributor-link journey, Drops and Comments tabs, comment and reply attribution, and signed-in account menu open short profile URLs: run Playwright and LiveView acceptance in features/steps/shorten-public-profile-urls__driver/journey_test.exs and features/steps/shorten-public-profile-urls__driver/attributions_test.exs (scenario)
- Pre-cutover backfill migration and new user registration produce distinct stable short IDs with working profile reloads and tabs: run migration cutover acceptance in features/steps/shorten-public-profile-urls__driver/cutover_test.exs (scenario)
- Retired UUID profile and tab URLs and unknown short IDs return HTTP 404 without redirecting while Drop short URLs still resolve: run HTTP acceptance in features/steps/shorten-public-profile-urls__driver/retired_urls_test.exs (scenario)

## Proof size
Cucumber runs in Node, while observing Phoenix LiveView rendering, Playwright browser navigation against the live Phoenix endpoint, Ecto migration backfill on pre-cutover PostgreSQL rows, and HTTP 404 responses requires Elixir ExUnit drivers under `features/steps/shorten-public-profile-urls__driver/`. Each scenario maps to the smallest focused driver needed to prove its requested outcome.

## Feasibility
- none
