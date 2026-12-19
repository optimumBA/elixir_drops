defmodule ShortenPublicProfileUrls.JourneyTest do
  use ElixirDropsWeb.FeatureCase, async: true

  import ElixirDrops.CommentsFixtures

  alias ElixirDrops.Drops.Drop
  alias PhoenixTest.Playwright.Frame

  @moduletag :feature
  @short_id_regex ~r/\A[ABCDEFGHJKLMNPQRTUVWXYZabcdefghijkmnopqrstuvwxyz12346789]{8}\z/

  defp js(session, label, script) do
    unwrap(session, fn %{frame_id: frame_id} ->
      wrapped = "(async () => { #{script} })()"
      result = Frame.evaluate(frame_id, wrapped, timeout: 10_000)
      assert result == "ok", "#{label}: #{inspect(result)}"
    end)
  end

  defp poll(session, label, script) do
    js(session, label, """
    const check = () => { #{script} };
    let r = check();
    for (let i = 0; i < 100 && r !== 'ok'; i++) {
      await new Promise((res) => setTimeout(res, 50));
      r = check();
    }
    return r;
    """)
  end

  test "guest follows contributor link from an existing Drop to short profile URL and tabs", %{
    conn: conn
  } do
    author = user_fixture(%{name: "Journey Author", github_username: "journey_author"})
    other = user_fixture(%{name: "Other Contributor", github_username: "other_contributor"})
    drop = drop_fixture(%Drop{}, author, %{title: "Short URL Journey Drop"})
    comment_fixture(drop, author, nil, %{body: "Journey author fixture comment"})
    drop_fixture(%Drop{}, other, %{title: "Other Contributor Drop"})

    author_short_id = Map.get(author, :short_id)

    assert is_binary(author_short_id) and Regex.match?(@short_id_regex, author_short_id),
           "expected author short_id in Drop ID format, got: #{inspect(author_short_id)}"

    expected_profile = "/u/#{author_short_id}"
    expected_drops = "/u/#{author_short_id}/drops"
    expected_comments = "/u/#{author_short_id}/comments"

    session =
      conn
      |> visit("/d/#{drop.short_id}")
      |> wait_for_element("h1")
      |> resize_window(1280, 800)

    # Verify the visible contributor link by accessible name and ensure it points to the short URL.
    poll(session, "drop contributor link uses author short URL", """
    const links = [...document.querySelectorAll('a')].filter(
      (a) => a.textContent.trim() === '#{author.github_username}'
    );
    if (links.length === 0) return 'contributor link not found';
    const href = new URL(links[0].href).pathname;
    if (href === '/u/#{author.id}') return 'contributor link still uses UUID: ' + href;
    if (href !== '#{expected_profile}') return 'unexpected contributor link href: ' + href;
    return 'ok';
    """)

    # Focus the exact contributor link by keyboard and press Enter to open the profile.
    unwrap(session, fn %{frame_id: frame_id} ->
      Frame.evaluate(frame_id, """
      (() => {
        const link = [...document.querySelectorAll('a')].find(
          (a) => a.textContent.trim() === '#{author.github_username}'
        );
        if (link) link.focus();
      })()
      """)

      focused =
        Frame.evaluate(frame_id, """
        (() => {
          const el = document.activeElement;
          return !!el && el.tagName === 'A' &&
            el.textContent.trim() === '#{author.github_username}' &&
            new URL(el.href).pathname === '#{expected_profile}';
        })()
        """)

      assert focused == true, "contributor link did not receive keyboard focus"
      Frame.press(frame_id, "*:focus", "Enter")
    end)

    poll(session, "profile opens at short URL with author content", """
    if (location.pathname !== '#{expected_profile}') return 'pathname is ' + location.pathname;
    const body = document.body.textContent || '';
    if (!body.includes('Journey Author')) return 'author name missing';
    if (!body.includes('Short URL Journey Drop')) return 'fixture Drop title missing';
    if (body.includes('Other Contributor Drop')) return 'wrong contributor Drop visible';
    const dropsTab = document.getElementById('profile-drops-tab');
    const commentsTab = document.getElementById('profile-comments-tab');
    if (!dropsTab || new URL(dropsTab.href).pathname !== '#{expected_drops}') return 'bad drops tab href';
    if (!commentsTab || new URL(commentsTab.href).pathname !== '#{expected_comments}') return 'bad comments tab href';
    return 'ok';
    """)

    # Follow Comments tab link and confirm short URL + fixture comment content.
    unwrap(session, fn %{frame_id: frame_id} ->
      {:ok, _} = Frame.click(frame_id, "#profile-comments-tab", %{timeout: 5_000})
    end)

    poll(session, "comments tab opens at short URL with fixture comment", """
    if (location.pathname !== '#{expected_comments}') return 'comments pathname is ' + location.pathname;
    const body = document.body.textContent || '';
    if (!body.includes('Journey author fixture comment')) return 'fixture comment missing';
    return 'ok';
    """)

    # Follow Drops tab link and confirm short URL + fixture Drop title.
    unwrap(session, fn %{frame_id: frame_id} ->
      {:ok, _} = Frame.click(frame_id, "#profile-drops-tab", %{timeout: 5_000})
    end)

    poll(session, "drops tab opens at short URL with fixture Drop", """
    if (location.pathname !== '#{expected_drops}') return 'drops pathname is ' + location.pathname;
    const body = document.body.textContent || '';
    if (!body.includes('Short URL Journey Drop')) return 'fixture Drop missing on Drops tab';
    return 'ok';
    """)
  end
end
