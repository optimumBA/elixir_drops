defmodule NormalizeDropControlLabels.LabelsTest do
  use ElixirDropsWeb.ConnCase, async: true

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures
  import Phoenix.LiveViewTest

  alias ElixirDrops.Drops.Drop
  alias ElixirDropsWeb.DropComponents

  setup %{conn: conn} do
    owner = user_fixture(%{github_id: 81_001, github_username: "label_owner"})
    other = user_fixture(%{github_id: 81_002, github_username: "label_other"})
    drop = drop_fixture(%Drop{}, owner, %{title: "Label Drop"})

    %{guest: conn, owner: sign_in_user(conn, owner), other: sign_in_user(conn, other), drop: drop}
  end

  test "owner edit action on the home card reads Edit Drop", %{owner: conn, drop: drop} do
    html = page(conn, ~p"/")

    assert edit_texts(html, drop) != [], "no edit action rendered on the home card"
    assert Enum.uniq(edit_texts(html, drop)) == ["Edit Drop"]
    refute html =~ "Edit drop"
  end

  test "owner edit action in the Drop page menu reads Edit Drop", %{owner: conn, drop: drop} do
    html = page(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

    assert edit_texts(html, drop) != [], "no edit action rendered in the Drop page menu"
    assert Enum.uniq(edit_texts(html, drop)) == ["Edit Drop"]
    refute html =~ "Edit drop"
  end

  test "owner edit action in the completed screenshot popup reads Edit Drop", %{drop: drop} do
    html =
      render_component(&DropComponents.generating_screenshots_popup/1,
        id: "screenshot-progress",
        target: nil,
        screenshot: %{
          status: :completed,
          url: "/images/label-drop.png",
          drop_short_id: drop.short_id,
          progress_value: 100
        }
      )

    assert edit_texts(html, drop) != [], "no edit action rendered in the screenshot popup"
    assert Enum.uniq(edit_texts(html, drop)) == ["Edit Drop"]
    refute html =~ "Edit drop"
  end

  test "guests and non-owners are offered no edit action", %{
    guest: guest,
    other: other,
    drop: drop
  } do
    for conn <- [guest, other], path <- [~p"/", ~p"/d/#{drop.short_id}/#{drop.slug}"] do
      html = page(conn, path)

      assert texts(html, "a[href$='/edit']") == [], "edit action offered on #{path}"
      refute html =~ "Edit Drop"
      refute html =~ "Edit drop"
    end
  end

  test "search placeholders read Search Drops in the navbar, mobile overlay and profile header",
       ctx do
    for {name, html, selectors} <- search_pages(ctx), selector <- selectors do
      assert attrs(html, input(selector), "placeholder") == ["Search Drops"],
             "#{name}: placeholder of #{selector}"
    end
  end

  test "search screenreader labels read Search Drops in the navbar and profile header", ctx do
    for {name, html, selectors} <- search_pages(ctx),
        selector <- selectors,
        selector != :overlay do
      assert texts(html, "label[for='#{label_target(selector)}']") == ["Search Drops"],
             "#{name}: screenreader label of the #{selector} search"
    end
  end

  test "search aria names read Search Drops on the mobile trigger and overlay input", ctx do
    for {name, html, selectors} <- search_pages(ctx) do
      if :desktop in selectors do
        assert attrs(html, "#search-trigger", "aria-label") == ["Search Drops"],
               "#{name}: aria name of the mobile search trigger"
      end

      assert attrs(html, input(:overlay), "aria-label") == ["Search Drops"],
             "#{name}: aria name of the mobile overlay input"
    end
  end

  # Every page lists the search controls that exist on it.
  defp search_pages(%{guest: guest, owner: owner, drop: drop}) do
    [
      {"guest home", page(guest, ~p"/"), [:desktop, :overlay]},
      {"signed-in home", page(owner, ~p"/"), [:desktop, :overlay]},
      {"signed-in Bookmarks", page(owner, ~p"/bookmarks"), [:desktop, :overlay]},
      {"signed-in profile", page(owner, ~p"/profile"), [:desktop, :overlay, :header]},
      {"guest Drop page", page(guest, ~p"/d/#{drop.short_id}/#{drop.slug}"), [:overlay]},
      {"signed-in Drop page", page(owner, ~p"/d/#{drop.short_id}/#{drop.slug}"), [:overlay]}
    ]
  end

  defp input(:desktop), do: "#desktop-search-query"
  defp input(:overlay), do: "#search-overlay input[name='query']"
  defp input(:header), do: "#profile-search-query"

  defp label_target(:desktop), do: "desktop-search-query"
  defp label_target(:header), do: "profile-search-query"

  defp page(conn, path) do
    {:ok, view, _html} = live(conn, path)
    render(view)
  end

  defp edit_texts(html, drop), do: texts(html, "a[href='/drops/#{drop.short_id}/edit']")

  defp texts(html, selector) do
    html
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(selector)
    |> Enum.map(&(&1 |> LazyHTML.text() |> String.split() |> Enum.join(" ")))
  end

  defp attrs(html, selector, name) do
    html
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(selector)
    |> LazyHTML.attribute(name)
  end
end
