defmodule ScreenshotProgressStaysWithItsAuthorTest do
  use ElixirDropsWeb.ConnCase, async: true

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures
  import Phoenix.LiveViewTest

  alias ElixirDrops.Drops
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Repo

  @code_body "Some text\n\n```elixir\nIO.puts(:saved)\n```"
  @popup "#screenshot-progress"

  setup %{conn: conn} do
    ana = user_fixture()
    ben = user_fixture()

    %{ana: ana, ben: ben, conn: sign_in_user(conn, ana)}
  end

  test "new form ignores another author's screenshot", %{ben: ben, conn: conn} do
    {:ok, view, _html} = live(conn, "/drops/new")

    assert_ignores_screenshot(view, drop_fixture(%Drop{}, ben, %{body: @code_body}))
  end

  test "edit form ignores another author's screenshot", %{ana: ana, ben: ben, conn: conn} do
    own_drop = drop_fixture(%Drop{}, ana)
    {:ok, view, _html} = live(conn, "/drops/#{own_drop.short_id}/edit")

    assert_ignores_screenshot(view, drop_fixture(%Drop{}, ben, %{body: @code_body}))
  end

  test "list keeps its place when another author's screenshot starts", context do
    %{ana: ana, ben: ben, conn: conn} = context
    ids = ana |> create_multiple_drops(40) |> Enum.reverse() |> Enum.map(& &1.id)
    other_drop = drop_fixture(%Drop{}, ben, %{body: @code_body})
    {:ok, view, _html} = live(conn, "/profile")
    load_next_batch(view)
    assert listed(view, ids) == Enum.take(ids, 30)

    send(view.pid, started(other_drop))
    settle(view)

    assert listed(view, ids) == Enum.take(ids, 30)
    refute has_element?(view, "#drop-#{other_drop.id}")

    load_next_batch(view)
    assert listed(view, ids) == ids
  end

  test "new form shows the progress and the screenshot of the Drop saved from it", context do
    %{ana: ana, conn: conn} = context
    {:ok, view, _html} = live(conn, "/drops/new")

    save(view, "Saved from the new form")

    drop = Repo.get_by!(Drop, title: "Saved from the new form", user_id: ana.id)
    assert_follows_screenshot(view, drop, ana)
  end

  test "edit form shows the progress and the screenshot of the Drop saved from it", context do
    %{ana: ana, conn: conn} = context
    drop = drop_fixture(%Drop{}, ana)
    {:ok, view, _html} = live(conn, "/drops/#{drop.short_id}/edit")

    save(view, "Saved from the edit form")

    assert_follows_screenshot(view, Repo.get!(Drop, drop.id), ana)
  end

  test "forms in other windows of the author stay without progress", context do
    %{ana: ana, conn: conn} = context
    drop = drop_fixture(%Drop{}, ana)
    {:ok, saving_form, _html} = live(conn, "/drops/#{drop.short_id}/edit")
    {:ok, new_form, _html} = live(conn, "/drops/new")
    {:ok, second_edit_form, _html} = live(conn, "/drops/#{drop.short_id}/edit")

    save(saving_form, "Saved in the first window")

    for view <- [new_form, second_edit_form], do: assert_no_progress(view)

    completed = complete(Repo.get!(Drop, drop.id), ana)
    Drops.broadcast_drop_screenshot_completion(completed, 60, :pending, %{action: "edit"})
    Drops.broadcast_drop_screenshot_completion(completed, 100, :completed, %{action: "edit"})

    for view <- [new_form, second_edit_form], do: assert_no_progress(view)

    settle(saving_form)
    assert has_element?(saving_form, "#{@popup} a[href='/drops/#{drop.short_id}/edit']")
  end

  test "form that saved two Drops follows the last one", %{ana: ana, conn: conn} do
    {:ok, view, _html} = live(conn, "/drops/new")
    save(view, "First saved")
    save(view, "Last saved")
    first = Repo.get_by!(Drop, title: "First saved", user_id: ana.id)
    last = Repo.get_by!(Drop, title: "Last saved", user_id: ana.id)

    send(view.pid, progress(complete(first, ana), 100, :completed))
    settle(view)

    assert has_element?(view, @popup, "Generating Code Screenshots...")
    refute has_element?(view, "#{@popup} a[href='/drops/#{first.short_id}/edit']")

    send(view.pid, progress(complete(last, ana), 100, :completed))
    settle(view)

    assert has_element?(view, "#{@popup} a[href='/drops/#{last.short_id}/edit']")
  end

  test "list reloads when a screenshot of an own Drop starts", %{ana: ana, conn: conn} do
    drop = drop_fixture(%Drop{}, ana, %{body: @code_body})
    {:ok, view, _html} = live(conn, "/profile")
    refute has_element?(view, "#drop-#{drop.id} .animate-spin")

    {:ok, pending} = Drops.update_drop(drop, ana, %{screenshot: %{status: :pending}})
    send(view.pid, started(pending))
    settle(view)

    assert has_element?(view, "#drop-#{drop.id} .animate-spin")
  end

  test "list shows an own Drop as finished after its completion", %{ana: ana, conn: conn} do
    drop = drop_fixture(%Drop{}, ana, %{body: @code_body, screenshot: %{status: :pending}})
    {:ok, view, _html} = live(conn, "/profile")
    assert has_element?(view, "#drop-#{drop.id} .animate-spin")

    send(view.pid, progress(complete(drop, ana), 100, :completed))
    settle(view)

    assert has_element?(view, "#drop-#{drop.id}", drop.title)
    refute has_element?(view, "#drop-#{drop.id} .animate-spin")
  end

  defp assert_ignores_screenshot(view, drop) do
    completed = %{drop | screenshot: %{drop.screenshot | internal_url: "/other-author.png"}}

    messages = [
      started(drop),
      progress(drop, 60, :pending),
      progress(completed, 100, :completed)
    ]

    for message <- messages do
      send(view.pid, message)
      assert_no_progress(view)
      refute render(view) =~ drop.short_id
    end
  end

  defp assert_no_progress(view) do
    settle(view)

    refute has_element?(view, @popup)
    refute has_element?(view, "#drops-editor-overlay")
    refute_push_event(view, "screenshot_generation_started", %{})
    refute_push_event(view, "screenshot_progress_update", %{})
  end

  defp assert_follows_screenshot(view, drop, user) do
    short_id = drop.short_id

    assert has_element?(view, @popup, "Generating Code Screenshots...")
    assert_push_event(view, "screenshot_generation_started", %{})

    send(view.pid, progress(drop, 60, :pending))
    settle(view)

    assert has_element?(view, @popup, "Generating Code Screenshots...")

    assert_push_event(view, "screenshot_progress_update", %{
      drop_short_id: ^short_id,
      progress: 60
    })

    send(view.pid, progress(complete(drop, user), 100, :completed))
    settle(view)

    assert has_element?(view, "#{@popup} img[src^='/finished-#{short_id}.png']")
    assert has_element?(view, "#{@popup} a[href='/drops/#{short_id}/edit']", "Edit Drop")
    assert has_element?(view, "#{@popup} a[href='/profile']", "View drops")
  end

  defp save(view, title) do
    view
    |> form("#drops-editor-form", drop: %{title: title, body: @code_body})
    |> render_submit()

    settle(view)
  end

  defp complete(drop, user) do
    {:ok, completed} =
      drop
      |> Repo.preload(:user)
      |> Drops.update_drop(user, %{
        screenshot: %{
          internal_url: "/finished-#{drop.short_id}.png",
          meta_url: "/finished-#{drop.short_id}-meta.png",
          status: :completed
        }
      })

    completed
  end

  defp started(drop), do: {Drops, [:drop, :screenshot_generation_started], drop}

  defp progress(drop, value, status) do
    {Drops, [:drop, :screenshot_generation_completion], drop, value, status, %{action: "edit"}}
  end

  defp load_next_batch(view) do
    view
    |> element("#infinite-scroll-marker")
    |> render_hook("load_more", %{})
  end

  defp listed(view, ids), do: Enum.filter(ids, &has_element?(view, "#drop-#{&1}"))

  # A page passes a message on to its form through its own mailbox, so the
  # first render lets the page handle it and the second lets the form.
  defp settle(view) do
    render(view)
    render(view)
  end
end
