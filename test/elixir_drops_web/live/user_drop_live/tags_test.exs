defmodule ElixirDropsWeb.UserDropLive.TagsTest do
  use ElixirDropsWeb.ConnCase, async: true

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures
  import Phoenix.LiveViewTest

  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Repo

  setup %{conn: conn} do
    user = user_fixture()

    %{conn: sign_in_user(conn, user), user: user}
  end

  describe "/drops/new" do
    test "suggests the tags of published Drops", %{conn: conn, user: user} do
      drop_fixture(%Drop{}, user, %{tags: ["oban"]})
      drop_fixture(%Drop{}, user, %{tags: ["unpublished"], screenshot: %{status: :pending}})

      {:ok, live, _html} = live(conn, ~p"/drops/new")

      assert has_element?(live, ~s|#drop-tag-suggestions option[value="oban"]|)
      refute has_element?(live, ~s|#drop-tag-suggestions option[value="unpublished"]|)
    end

    test "saves added tags, including text still in the field", %{conn: conn} do
      {:ok, live, _html} = live(conn, ~p"/drops/new")

      add_tags(live, "Phoenix LiveView")
      add_tags(live, "oban")
      remove_tag(live, "oban")

      live
      |> form("#drops-editor-form",
        drop: %{title: "Tagged", body: "Plain words.", tag_input: "ecto"}
      )
      |> render_submit()

      drop = Repo.get_by!(Drop, title: "Tagged")
      assert drop.tags == ["phoenix-liveview", "ecto"]
      assert_redirect(live, ~p"/d/#{drop.short_id}/#{drop.slug}")
    end

    test "shows the error of a refused tag and saves nothing", %{conn: conn} do
      {:ok, live, _html} = live(conn, ~p"/drops/new")

      add_tags(live, "c++")

      html =
        live
        |> form("#drops-editor-form", drop: %{title: "Refused", body: "Plain words."})
        |> render_submit()

      assert html =~ "c++ may only use the letters a-z, numbers and hyphens"
      assert has_element?(live, ~s|button[aria-label="Remove tag c++"]|)
      refute Repo.get_by(Drop, title: "Refused")
    end

    test "keeps a sixth tag and refuses to save it", %{conn: conn} do
      {:ok, live, _html} = live(conn, ~p"/drops/new")

      add_tags(live, "a,b,c,d,e")

      html =
        live
        |> form("#drops-editor-form",
          drop: %{title: "Six", body: "Plain words.", tag_input: "f"}
        )
        |> render_submit()

      assert html =~ "may have at most 5 tags"
      assert has_element?(live, ~s|button[aria-label="Remove tag f"]|)
      refute Repo.get_by(Drop, title: "Six")
    end

    test "restores the edited tags when the form is recovered", %{conn: conn} do
      {:ok, live, _html} = live(conn, ~p"/drops/new")

      live
      |> with_target("#drops-form")
      |> render_hook("recover", %{drop: %{title: "Back", body: "Plain.", tags: ["oban"]}})

      assert has_element?(live, ~s|button[aria-label="Remove tag oban"]|)
    end
  end

  describe "/drops/:short_id/edit" do
    test "removes every stored tag", %{conn: conn, user: user} do
      drop =
        drop_fixture(%Drop{}, user, %{
          body: "Plain words.",
          title: "Stored",
          tags: ["oban", "ecto"]
        })

      {:ok, live, _html} = live(conn, ~p"/drops/#{drop.short_id}/edit")

      remove_tag(live, "oban")
      remove_tag(live, "ecto")

      live
      |> form("#drops-editor-form")
      |> render_submit()

      assert Repo.get!(Drop, drop.id).tags == []
    end
  end

  describe "/d/:short_id/:slug" do
    test "links each tag", %{conn: conn, user: user} do
      drop = drop_fixture(%Drop{}, user, %{tags: ["oban", "ecto"]})

      {:ok, live, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      assert has_element?(live, ~s|a[href="/tags/oban"]|, "oban")
      assert has_element?(live, ~s|a[href="/tags/ecto"]|, "ecto")
    end

    test "does not show topics without tags", %{conn: conn, user: user} do
      drop = drop_fixture(user)

      {:ok, live, _html} = live(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")

      refute has_element?(live, ~s|a[href^="/tags/"]|)
      refute has_element?(live, ~s|ul[aria-label="Topics"]|)
    end
  end

  defp add_tags(live, text) do
    live
    |> element("#drop-tags-input")
    |> render_hook("add_tags", %{tags: text})
  end

  defp remove_tag(live, tag) do
    live
    |> element(~s|button[aria-label="Remove tag #{tag}"]|)
    |> render_click()
  end
end
