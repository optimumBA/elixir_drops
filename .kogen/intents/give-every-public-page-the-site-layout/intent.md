# Give every public page the site layout

Slug: give-every-public-page-the-site-layout
Model: not applicable — the request is the whole contract
Acceptance:

## Feasibility

- none

## Source comparison

- addressed: the request below is the whole contract, quoted unchanged.

## Request

### give-every-public-page-the-site-layout
Depends-on: download-the-tailwind-binary-again

### Problem

The shared layout `ElixirDropsWeb.Layouts.app/1` holds only flash messages, content and a footer. The site header with navigation (`ElixirDropsWeb.DropComponents.navbar/1`) is added separately by each LiveView template. Controller pages never add it: `/tags/:tag`, `/archive`, `/sponsors` and the newsletter pages show a logo and at most one link, with no search, sign-in or account menu. The 404 page (`error_html/404.html.heex`) has no header, footer or app script, and the 500 page is bare text. These pages look unfinished.

### Need

- One default layout, `Layouts.app`, renders the site header with navigation, the content and the footer. There is no second layout without the header.
- Every HTML page a visitor sees uses it:
  - LiveViews `DropLive.Index`, `DropLive.Show`, `ProfileLive.Show`, `UserDropLive.Index`, `BookmarkLive.Index`, which stop rendering the navbar themselves;
  - templates `topic_html/show`, `archive_html/index`, `sponsors_html/index`, `newsletter_html/confirm`, `newsletter_html/status`, `newsletter_html/unsubscribe`;
  - `ErrorHTML` 404 and 500, including a router miss. The 500 page must not need the database or a session.
- The hand-written per-page header elements with the logo go. Their existing "All drops" and "Latest drops" links stay as links in the page content.
- Every control shown in the header works on every page that shows it, signed out and signed in: logo, search (suggestions, and submitting lands on the home search results), mobile search, create button, notifications, account menu, "Sign in with GitHub" returning to the current page.
- Add no new copy. Keep each page's status, title, meta tags, canonical link and heading. The 404 page keeps noindex and both recovery links. The 500 page says "Internal Server Error" as today.
- Stays bare: `/d/:id/code_snippet` (screenshot source behind basic auth). Markdown, feeds, sitemap, health and redirects are unchanged.
- Update the tests that depend on the old markup, including `error_html_test.exs`. Unit and feature tests stay green.
- In `spec/discovery.md` add: **U01 — default layout (intent).** Every HTML page a visitor sees has the site header with navigation and the footer; only the screenshot code snippet is bare. Add its row to `spec/coverage.md`. T01 is unchanged: a tag with no published Drop stays 404.

### Acceptance

From the repository root, with Postgres for tests. Fails on unchanged main (pages have no `nav.nav-primary`), passes after.

```sh
f=test/zz_default_layout_acceptance_test.exs
cat > "$f" <<'EOF'
defmodule ElixirDropsWeb.DefaultLayoutAcceptanceTest do
  use ElixirDropsWeb.ConnCase, async: false

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures

  defp check(html) do
    doc = Floki.parse_document!(html)
    assert length(Floki.find(doc, "nav.nav-primary")) == 1
    assert length(Floki.find(doc, "header")) == 1
    assert Floki.find(doc, ~s(footer a[href="/sponsors"])) != []
    assert Floki.find(doc, ~s(script[src*="/assets/js/app"])) != []
  end

  test "controller pages", %{conn: conn} do
    drop_fixture(%ElixirDrops.Drops.Drop{}, user_fixture(), %{
      tags: ["elixir"],
      screenshot: %{status: :completed}
    })

    for path <- ["/tags/elixir", "/archive", "/sponsors"] do
      conn |> get(path) |> html_response(200) |> check()
    end

    for path <- ["/subscribe/confirm/x", "/unsubscribe/x"] do
      conn |> get(path) |> html_response(404) |> check()
    end
  end

  test "not found pages", %{conn: conn} do
    conn |> get("/no-such-page") |> html_response(404) |> check()

    for path <- ["/tags/unknown", "/d/zzzzzzzz/x", "/u/zzzzzzzz"] do
      {404, _headers, body} = assert_error_sent(404, fn -> get(conn, path) end)
      check(body)
    end
  end

  test "server error page" do
    html = Phoenix.Template.render_to_string(ElixirDropsWeb.ErrorHTML, "500", "html", [])
    check(html)
    assert html =~ "Internal Server Error"
  end
end
EOF
MIX_ARCHIVES="${MIX_ARCHIVES:-${MIX_HOME:-$HOME/.mix}/archives-otp27}" mise exec -- mix test "$f"; s=$?; rm "$f"; test $s -eq 0
```
