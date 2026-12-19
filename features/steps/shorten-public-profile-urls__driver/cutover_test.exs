defmodule ShortenPublicProfileUrls.CutoverTest do
  use ElixirDropsWeb.ConnCase, async: false

  # Reads the pre-cutover row committed before mix test ran on this isolated partition.
  @moduletag serial: "verifies pre-cutover migrated user row on isolated test partition"

  import ElixirDrops.CommentsFixtures
  import ElixirDrops.DropsFixtures
  import Phoenix.LiveViewTest

  alias ElixirDrops.Accounts
  alias ElixirDrops.Accounts.User
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Repo

  @existing_user_id "11111111-1111-4111-8111-111111111111"
  @short_id_regex ~r/\A[ABCDEFGHJKLMNPQRTUVWXYZabcdefghijkmnopqrstuvwxyz12346789]{8}\z/

  defp assert_valid_short_id!(user, label) do
    short_id = Map.get(user, :short_id)

    assert is_binary(short_id) and Regex.match?(@short_id_regex, short_id),
           "#{label}: expected 8-char Drop-format short_id, got #{inspect(short_id)}"

    refute short_id == user.id, "#{label}: short_id must not equal UUID"
    short_id
  end

  test "existing and newly created contributors have distinct stable short IDs and working profile tabs",
       %{conn: conn} do
    existing = Repo.get!(User, @existing_user_id)
    existing_sid = assert_valid_short_id!(existing, "existing pre-cutover contributor")

    {:ok, newly_created} =
      Accounts.get_or_create_user(%{
        avatar: "https://avatars.githubusercontent.com/u/901002?v=4",
        email: "new-contributor@example.com",
        github_id: 901_002,
        github_username: "new_contributor",
        name: "New Contributor"
      })

    new_sid = assert_valid_short_id!(newly_created, "newly created contributor")

    assert existing_sid != new_sid,
           "expected distinct short IDs for existing and new contributors, both were #{inspect(existing_sid)}"

    # Short IDs stay stable across reloads and user attribute updates.
    {:ok, updated_existing} =
      Accounts.update_user(existing, %{name: "Existing Contributor Updated"})

    assert Map.get(updated_existing, :short_id) == existing_sid
    assert Map.get(Repo.get!(User, existing.id), :short_id) == existing_sid
    assert Map.get(Repo.get!(User, newly_created.id), :short_id) == new_sid

    existing_drop = drop_fixture(%Drop{}, updated_existing, %{title: "Existing Contributor Drop"})
    comment_fixture(existing_drop, updated_existing, nil, %{body: "Existing Contributor Comment"})

    new_drop = drop_fixture(%Drop{}, newly_created, %{title: "New Contributor Drop"})
    comment_fixture(new_drop, newly_created, nil, %{body: "New Contributor Comment"})

    for {user, sid, expected_drop, expected_comment, other_drop} <- [
          {updated_existing, existing_sid, "Existing Contributor Drop",
           "Existing Contributor Comment", "New Contributor Drop"},
          {newly_created, new_sid, "New Contributor Drop", "New Contributor Comment",
           "Existing Contributor Drop"}
        ] do
      # Initial load and reload of /u/<short_id> as a guest.
      {:ok, _view1, html1} = live(conn, "/u/#{sid}")
      {:ok, _view2, html2} = live(conn, "/u/#{sid}")

      for html <- [html1, html2] do
        assert html =~ user.name
        assert html =~ user.github_username
        assert html =~ expected_drop
        refute html =~ other_drop
      end

      # Signed-in visitor sees identical public visibility.
      {:ok, _signed_view, signed_html} = live(sign_in_user(conn, newly_created), "/u/#{sid}")
      assert signed_html =~ user.name
      assert signed_html =~ expected_drop

      # Drops tab by short URL.
      {:ok, drops_view, drops_html} = live(conn, "/u/#{sid}/drops")
      assert has_element?(drops_view, "#profile-drops-tab[aria-current='page']")
      assert drops_html =~ expected_drop
      refute drops_html =~ other_drop

      # Comments tab by short URL.
      {:ok, comments_view, _} = live(conn, "/u/#{sid}/comments")
      comments_html = render_async(comments_view, 10_000)
      assert has_element?(comments_view, "#profile-comments-tab[aria-current='page']")
      assert comments_html =~ expected_comment
    end
  end
end
