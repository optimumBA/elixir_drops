# Update drop sponsor campaign tag to Q1 2027

Slug: update-drop-sponsor-campaign-tag-q1-2027
Model: not applicable — the request is the whole contract
Acceptance:

## Feasibility

- none

## Source comparison

- addressed: the request below is the whole contract, quoted unchanged.

## Request

### Update drop sponsor campaign tag to Q1 2027

### Problem
Clicking the native sponsor placements on Drop pages (`/go/appsignal/drop-banner` and `/go/appsignal/drop-sidebar`) currently redirects visitors with `utm_campaign=appsignal_q3_2026` even though the approved Q1 2027 campaign began on January 1, 2027.

### Need
Update the drop sponsor destination campaign tag from `appsignal_q3_2026` to `appsignal_q1_2027` so Q1 2027 clicks are attributed to the Q1 campaign. Keep `utm_source=elixirdrops`, `utm_medium=native`, `utm_content=drop-banner` and `utm_content=drop-sidebar`, the sponsor copy, placements, and click/impression tracking unchanged.

### Acceptance
1. Requesting `/go/appsignal/drop-banner` returns a `302` redirect whose `Location` header is `https://www.appsignal.com/?utm_source=elixirdrops&utm_medium=native&utm_campaign=appsignal_q1_2027&utm_content=drop-banner`.
2. Requesting `/go/appsignal/drop-sidebar` returns a `302` redirect whose `Location` header is `https://www.appsignal.com/?utm_source=elixirdrops&utm_medium=native&utm_campaign=appsignal_q1_2027&utm_content=drop-sidebar`.
3. No Drop page sponsor placement or redirect still emits `utm_campaign=appsignal_q3_2026`, and existing sponsor impression and click tracking continues to record events normally.
