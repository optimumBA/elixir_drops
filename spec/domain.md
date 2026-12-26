# Identity, content and discussion

Executable owner: [app.qnt](../quint/app.qnt). Cross-component admission:
[system.qnt](../quint/system.qnt). Source owners are linked in [coverage](coverage.md).

## Accounts and sessions

**A01 — GitHub identity (baseline).** A validated OAuth profile creates or retrieves
one user by unique GitHub ID. Avatar, email, GitHub ID, username and name are required
by registration. Existing users are reused; current code does not refresh their
profile on each login. Invalid OAuth or invalid registration must not create a
session. The model's user number represents a previously validated GitHub identity;
provider responses and concurrent registration uniqueness are implementation checks.

**A02 — token lifecycle (baseline).** Successful GitHub login clears that user's old
stored tokens, generates a fresh session token, renews/clears the browser session,
and writes a signed remember-me cookie. The stored token is valid for strictly less
than 60 days from issuance; it is invalid at the boundary. A cookie restores a
missing browser-session token only when the backing token remains valid. Logout
revokes the active token, clears session/cookie and disconnects its live socket.
Multiple browsers can retain old cookie bytes but cannot authenticate new requests
with revoked tokens. Token entropy, signing, CSRF and TLS are platform contracts.

**A03 — access boundary (baseline intent).** Visitors can read public content and
search. A valid authenticated principal is required for `/profile`, `/bookmarks`, new/edit Drop
flows, comment writes, bookmark saves and removals, private history deletion and marking notifications read.
Identity is server-derived. Never accept an actor/owner from client form fields.
Application entry points must enforce these checks; hidden controls are not checks.
The model validates a token at command admission; existing warm LiveView revocation
semantics are an explicit refinement in G10, not a proven runtime property.

## Drops

**D01 — validation and identity (baseline).** Publishing requires nonblank title and
body, with title length at most 255 characters. Ecto trims blank strings; the model
uses post-normalization lengths. There is no extra body-size limit. The author comes
from the session. Generate a unique eight-character short ID independently of client
input, retrying a collision before reporting success. The model uses unique finite
Drop IDs in place of generated UUIDs and short IDs; collision retry remains a source
test obligation. Public URLs use the short ID, screenshot routes use the UUID.

**D02 — edits (baseline intent).** Only the author edits an existing Drop. Preserve
its identity, author and creation time; update its content/modification time. The
model revision is a logical content version, not a promised optimistic-lock field.
Rejected, invalid or missing-target commands leave persisted content unchanged and
must not enqueue derived work. Successful saves invalidate server Markdown caches.
There is no application Drop-delete command in this baseline.

**D03 — publication (baseline).** A saved Drop exists publicly immediately: there is
no draft or approval column. Screenshot status can keep it out of the homepage;
it does not remove its detail page, archive or Markdown representation. Profiles
include the author's pending/failed Drops. Creating a Drop broadcasts a creation
message; image progress/completion uses separate messages. Broadcasts are transient;
reconnect reloads persistent state and must not rely on replay of past PubSub events.

**D04 — topic tags (intent).** A Drop has an ordered list of zero to five tags chosen
by its author; nothing classifies Drops automatically. Before validation each tag is
trimmed and lowercased and its runs of spaces and underscores become `-`; blank entries
are dropped and duplicates removed, keeping the first. A tag is at most 40 characters of
`a-z`, `0-9` and `-`. An invalid tag or a sixth distinct one rejects the whole command
with an error on `tags`; nothing is silently discarded. The column is a non-null array,
empty by default.

## Comments and replies

**C01 — creation (baseline plus access intent).** Signed-in users can write comments
of 1–1000 characters on an existing Drop. They can reply to an existing top-level
comment on the same Drop. Replies cannot have replies. Cross-Drop parents are rejected
by the contract and by `Comments.create_comment/4` (G02: the page still loads the supplied parent ID with `get_comment!/1`).

**C02 — edits/deletion (baseline intent).** Only the comment author can edit or delete
it. An edit preserves author, Drop and parent, and records `edited_at`. Physical
parent deletion cascades to direct replies and all notifications referencing them;
reply deletion leaves its parent. The total displayed count includes replies; the
pagination count includes top-level comments only. There is no soft-delete state
or implicit moderator override. Deletion is authorized on the server: the current
user must be the author and the comment must belong to the Drop being viewed, else
nothing changes. Edits are authorized the same way by `Comments.edit_comment/4` (G01: `change_edit_comment_form` still loads a supplied ID with `get_comment!/1`).

**C03 — reading (baseline).** Top-level comments are ordered by insertion time then
ID, newest first, in pages of 10 using offset. Each root preloads its replies,
newest first. A reply deep link opens the parent container and locates the comment.
Concurrent inserts can move offset page boundaries; snapshot pagination for comments
is not claimed. Deleting a root requires updating both total and root counts (G11).

## Bookmarks

**K01 — private saves (intent).** A signed-in account can save and remove a Drop with
the Bookmark action in every Drop card menu and on the Drop page. A bookmark is one
row per account and Drop, created with its save time; saving a saved Drop or removing an
unsaved one changes nothing, and deleting a Drop or account removes its bookmarks. The
action has one shared handler, so every list and the Drop page agree on saved state. A
visitor sees the same control, is prompted to sign in when selecting it and saves nothing.

**K02 — privacy and list (intent).** `/bookmarks` lists exactly the viewing account's
saved Drops, latest save first (a re-saved Drop returns to the top), in batches on
`load_more`, with a "No bookmarks yet" empty state. Only the Drop page shows an
aggregate bookmark count, publicly when above zero. No page, markup or route reveals who
bookmarked a Drop or another account's list, and the public profile exposes no bookmarks.

## Notifications

**N01 — recipients (baseline).** A root comment notifies the Drop author if different
from the actor. A reply notifies the root author as `reply_to_comment`, and also the
Drop author as `comment_on_post` if that person differs from both root author and
actor. If root and Drop author are the same person, send the reply notice only.
Never notify the actor about their own action. Each notice belongs to its recipient.

**N02 — independent failure (baseline).** Comment persistence precedes notification
insertion. An insert can fail while the comment remains saved; failure is swallowed
and is not a durable automatic retry promise. The model separates pending attempts
from successfully stored notices to explore this window. A successful notice is
broadcast on `notifications-<recipient_id>`; that broadcast is not durable storage.

**N03 — read state (baseline).** The feed contains unread notices only, newest first,
in pages of 10. Counts are unread counts. Mark-all-read affects only the current
recipient, preserves stored notices and empties that recipient's live unread view.
A subsequent notice is unread. Comment deletion removes its notices through foreign
keys. Timestamp-only notification cursors can omit tied entries (G03).

## Newsletter subscriptions

**L01 — subscriber record and double opt-in (intent).** Subscribers are stored in
`newsletter_subscribers` with a binary UUID primary key, trimmed lowercased unique
`email`, `status` (`"pending"`, `"active"`, or `"unsubscribed"`, default `"pending"`),
`confirm_token`, `confirm_token_expires_at`, `confirmation_sent_at`,
`unsubscribe_token`, `confirmed_at`, `unsubscribed_at`, and UTC timestamps. Invalid
emails are rejected without persistence. Valid subscribe requests return the same
uniform confirmation-check response for new, `pending`, `active`, and `unsubscribed`
addresses. An `active` subscriber stays `active` and receives zero emails. An
`unsubscribed` subscriber may re-request confirmation as `pending` with a fresh
token. Confirmation emails are sent from `ElixirDrops <drops@elixirdrops.net>` via
`Swoosh.Adapters.Resend` in production when `RESEND_API_KEY` is configured and
non-empty; when unset or empty in production, subscriptions are disabled and nothing
is sent.

**L02 — rate limits, token expiry, and token clearing (intent).** Subscription
requests are rate-limited to at most 1 confirmation email per address per hour and
at most 10 accepted requests per client IP per hour. Confirmation tokens expire after
7 days and only a `pending` subscriber with a non-expired confirmation token can be
confirmed to `active`. Unsubscribing sets `status` to `"unsubscribed"`, records
`unsubscribed_at`, and clears both `confirm_token` and `unsubscribe_token`.
Production dump sanitization deletes every row of `newsletter_subscribers`.
