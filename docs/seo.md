# Search and archive pages

`ElixirDrops.Drops.list_all_drops/0` is the collection source for both `/archive`
and `/index.md`. The archive is the compact, crawler-readable HTML list of every
public Drop; the Markdown index keeps its summaries for existing consumers. The
Markdown index at `/index.md`, or negotiated on `/`, canonicalizes to the home
page `/`, matching the root HTML canonical link. Markdown negotiated on
`/archive` keeps `/archive` as its canonical. A Drop's `.md` representation canonicalizes to that Drop's HTML
page. The latest-first masonry homepage remains a separate, self-canonical page.

`GET /`, `GET /archive` and `GET /d/:short_id/:slug` sent with `Accept: text/markdown`
answer with Markdown: the index for the first two, the Drop for the third, each
with a `Link` header naming its canonical HTML page. Requests preferring HTML, or
stating no preference, get HTML. Both answers send `Vary: Accept`.

A Drop page lives at `/d/:short_id/:slug`. The short ID alone identifies the Drop;
the slug follows its title. `/d/:short_id` and any other slug answer 301 to the
current address, keeping the query string. Sitemap, feed, structured data, weekly
digest and internal links all name the slug URL.

A Drop page uses the Drop's title as its page, Open Graph and X title. An unknown
Drop answers 404 without a redirect, in every representation.

The SEO metadata component owns the standard description and any explicitly
assigned canonical. The home LiveView, Drop LiveView and archive controller assign
their own canonical URLs; utility and authenticated pages do not inherit the home
canonical. Drop descriptions combine the title and a Markdown-stripped body
summary, escaped by HEEx when emitted. The sitemap is generated from the same
complete Drops query, includes `/archive`, and keeps each Drop's existing
`updated_at` date as `lastmod`.

Every successful Drop publication queues sitemap generation. The worker rebuilds
the complete current collection so creates, edits and removed Drops cannot leave
an appended or stale entry. Writes are serialized in the application and replace
the sitemap atomically. Ordering follows `inserted_at` newest first for a stable
collection view; it is a consistency choice and makes no search-ranking claim.

## Topic pages

`/tags/:tag` is a server-rendered list of the published Drops (screenshot status
completed or skipped) carrying that tag, newest first, with ordinary links to each
Drop. It has its own canonical URL, and its title and meta description name the
tag. A tag without a published Drop answers 404. Drop pages link their tags as
followed links.

The sitemap lists each tag of the published Drops once and no other. Publication,
including publication through screenshot completion, already queues sitemap
generation, so topic entries need no job of their own.

## Discovery

`robots.txt` advertises `/sitemap.xml`, which includes `/archive`, every
public Drop and every active `/tags/:tag` page. The archive exposes ordinary HTML links to those Drops. The homepage
body links to the archive with a visible "Browse all Drops" link just above the
Latest Drops feed, so the archive is reachable from the initial HTML without
JavaScript. The shared app footer renders a visible "Sponsorship" link to
`/sponsors` on every page, and the sitemap lists `/sponsors` next to `/archive`.
The header has no archive link, per the owner’s design preference; no
hidden link is used.
An `Allow: /archive` directive would control crawl permission, not request
discovery, so it is unnecessary with the current robots rules. Sitemap discovery
is a hint and does not guarantee crawling or indexing.

`/llms.txt` is a static file (`priv/static/llms.txt`) that describes the site to
agents and links the homepage, archive, Markdown index, sitemap and the Drop
`.md` URL pattern. GitHub sign-in links carry `rel="nofollow"`.

`/feed.xml` serves an RSS 2.0 feed of the latest 50 Drops (`application/rss+xml`,
UTF-8) outside the browser pipeline, and `/rss.xml` permanently redirects (`301`)
to `/feed.xml`. The root HTML layout advertises `/feed.xml` with an
`alternate` RSS autodiscovery `<link>` inside `<head>`.

## Local verification

From the repository root:

Use `mise exec --` for Mix and Make commands so `.tool-versions` selects the
project's pinned Elixir and Erlang versions.

1. Run `mise exec -- mix test test/elixir_drops_web/controllers/archive_controller_test.exs`.
2. Run the Markdown controller, Drop LiveView and sitemap tests, then `mise exec -- make ci`.
3. Open `/archive`, `/`, a Drop HTML page, `/index.md`, a Drop `.md` URL, and
   `/robots.txt`; confirm complete archive links, self-canonicals, Markdown Link
   headers, and the sitemap location.

After an authorized production deployment, submit the updated sitemap once in
Google Search Console, record the submission date and reported fetch state, then
reopen the property later to verify processing. A successful submission is not a
promise of indexing or ranking.
