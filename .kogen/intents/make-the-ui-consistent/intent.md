# Make the ui consistent

Slug: make-the-ui-consistent
Model: not applicable — the request is the whole contract
Acceptance:

## Feasibility

- none

## Source comparison

- addressed: the request below is the whole contract, quoted unchanged.

## Request

### make-the-ui-consistent
Depends-on: give-every-public-page-the-site-layout

### Problem
W = lib/elixir_drops_web, DC = W/live/drop_components.ex. unstyled tables and profile comment code; drop extras wider than the article (W/live/drop_live/show.html.heex:30); uneven page widths; wrapping phone header and card footers, Create button often missing (DC:31, 232, 861); sideways scroll (W/live/drops_list_helper.ex, profile); backticks in titles and excerpts; uneven rules (DC:332, 364, W/live/comment_components.ex:24); tall strip above code (.drop-body mb-5 in app.css); half-lavender editor headings.

### Need
- Owner's binding rule: style and UI only; drop Markdown content does not change. No migration, seed, script, task or one-off editing a title, body, excerpt or comment; storage on create/edit is unchanged. Fix only in templates, CSS, rendering. DC to_html keeps its options, elements and text.
- Header, content, footer share one column: max 1200px, centred, padding 16px below 768px, else 32px. Content starts at its left edge; banners may bleed. Max 3 card columns. Editor included; error bodies stay centred.
- Drop extras go in the article column; rules are 1px gray-200; comments keep only the top one.
- Tables get cell padding, 1px borders, own scroll. Profile comments use comment-body. Code strip max 44px. Editor headings plain white.
- Below 640px: GitHub mark and "Sign in" (DOM text unchanged). Layout renders one phone Create button, not on the editor; empty My drops keeps only its inline link. Card footers stay one row, truncating.
- Titles render inline code as code; meta, aria, alt, feed, reply excerpts plain. Excerpts stop before the first code fence, no dots after . ! ?
- Email box h2 "ElixirDrops weekly digest".
- At zero, hide counts on cards and drop page, and "(0)" on Comments.
- Keep sponsor blocks, colours, controls, code previews. Update old tests; add the column rule to spec/discovery.md.

### Acceptance
Repository root, Postgres. Fails on main.

```sh
f=test/zz_ui_test.exs
cat > $f <<'EOF'
defmodule ZzUiTest do
use ElixirDropsWeb.FeatureCase, async: false
alias ElixirDrops.{CommentsFixtures, Drops.Drop, Repo}
@js ~S"""
const w=document.documentElement.clientWidth, E=Math.max((w-1200)/2,0)+(w<768?16:32), p=location.pathname;
const q=s=>document.querySelector(s), all=s=>[...document.querySelectorAll(s)];
const css=(s,k)=>parseFloat(getComputedStyle(q(s))[k]), box=s=>q(s)?.getBoundingClientRect();
const bad=[], need=(ok,m)=>ok||bad.push(m), F='.drop-full-content', M='[id$="-newsletter-form"]';
await new Promise(r=>setTimeout(r,1200));
need(document.documentElement.scrollWidth<=w,'sideways scroll');
if(w>390) for(const s of [LEFT,'header nav.nav-primary','footer a']) need(Math.abs(box(s)?.left-E)<=2,'left edge '+s);
need(!all('h1,h2,h3,a,.drop-body').some(e=>e.innerText.includes('`')),'backtick');
need(!q(M)||q(M+' h2')?.innerText==='ElixirDrops weekly digest','email label');
need(!/\b0 comments|Comments \(0\)/.test(document.body.innerText),'zero shown');
if(q(F)) need(box(M).right<=box('div:has(> h1)').right+2,'two columns');
if(q(F+' td')) need(css(F+' td','paddingLeft')&&css(F+' .copy-prompt','height')<=44,'table or code strip');
if(p.endsWith('/comments')) need(css('#profile-comments-list pre','paddingLeft'),'comment code');
if(w<640){
const a=q('header a[href^="/auth/github"]');
need(box('header').height<=72&&(!a||a.innerText.trim()==='Sign in'),'phone header');
need(p==='/drops/new'||box('#create-drop-btn-mobile')?.width>0,'no Create button');
need(all('.drop-card .drop-meta').every(m=>m.offsetHeight<=32),'footer wraps');
}
return bad;
"""
@md "# H\n\n`c` [l](/x)\n\n- i\n\n| a |\n|---|\n| 1 |\n\n```elixir\n:ok\n```"

defp walk(session, pages) do
unwrap(session, fn %{frame_id: frame} ->
bad =
  for width <- [320, 393, 1440], {path, left} <- pages do
    resize_window(session, width, 800)
    visit(session, path)
    js = "(async()=>{const LEFT=#{Jason.encode!(left)};\n" <> @js <> "})()"
    {width, path, PhoenixTest.Playwright.Frame.evaluate(frame, js, timeout: 10_000)}
  end
assert Enum.reject(bad, &(elem(&1, 2) == [])) == []
end)
end
defp seed do
  user = user_fixture(%{github_username: "long-contributor-login"})
  attrs = %{tags: ["elixir"], screenshot: %{status: :completed}, title: "`t`", body: @md}
  drop = drop_fixture(%Drop{}, user, attrs)
  note = CommentsFixtures.comment_fixture(drop, user, nil, %{body: @md})
  {user, drop, note, attrs}
end
test "ui", %{conn: conn} do
  Application.put_env(:elixir_drops, :newsletter_enabled, true)
  {user, drop, _, attrs} = seed()
  bare = drop_fixture(%Drop{}, user, %{attrs | body: "x"})

  conn
  |> visit("/")
  |> walk([
    {"/", ".drop-card"}, {"/d/#{drop.short_id}/#{drop.slug}", "h1"}, {"/d/#{bare.short_id}/#{bare.slug}", "h1"},
    {"/u/#{user.short_id}/drops", "#profile-drops-tab"}, {"/u/#{user.short_id}/comments", "#profile-comments-list"},
    {"/archive", "h1"}
  ])
  |> sign_in_user(user)
  |> walk([{"/bookmarks", "#secondary-nav-links"}, {"/drops/new", ".drop-text-editor"}])
end
test "content untouched" do
  {_, drop, note, _} = seed()
  assert %{title: "`t`", body: @md} = Repo.reload!(drop)
  assert Repo.reload!(note).body == @md
  html = @md |> ElixirDropsWeb.DropComponents.to_html() |> Phoenix.HTML.safe_to_string()
  tree = html |> Floki.parse_fragment!() |> Floki.traverse_and_update(fn {t, _, c} -> {t, [], c}; o -> o end)
  assert :erlang.phash2(tree) == 124617143
end
end
EOF
export MIX_ENV=test MIX_ARCHIVES="${MIX_ARCHIVES:-${MIX_HOME:-$HOME/.mix}/archives-otp27}"
mise exec -- mix assets.build && FEATURE_TESTS=true PW_TIMEOUT=5000 mise exec -- mix test $f; s=$?; rm $f; test $s -eq 0
```

Content untouched:

```sh
p="priv/repo lib/mix scripts rel lib/elixir_drops/release.ex lib/elixir_drops/drops* lib/elixir_drops/comments*"
b=$(git merge-base HEAD origin/main 2>/dev/null || git merge-base HEAD main)
git diff --quiet $b -- $p && test -z "$(git ls-files -o --exclude-standard -- $p)"
```
