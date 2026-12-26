defmodule SearchWorksOnEveryPageThatShowsItTest do
  # Recording a search runs in a task of the application's supervisor; the tests
  # wait for it, so they do not run beside each other.
  use ElixirDropsWeb.ConnCase, async: false

  import Ecto.Query
  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures
  import ElixirDrops.SearchFixtures
  import Phoenix.LiveViewTest

  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Repo
  alias ElixirDrops.Search.PopularSearch
  alias ElixirDrops.Search.SearchHistory

  @input "#mobile-search-input input[name='query']"
  @options "#mobile-search-dropdown [role='option']"
  @history "zzhistory phrase"
  @popular "zzpopular phrase"

  setup do
    author = user_fixture(%{github_username: "search_author"})
    reader = user_fixture(%{github_username: "search_reader"})
    drop = drop_fixture(%Drop{}, author, %{title: "Shown Drop Title"})
    %{author: author, drop: drop, reader: reader}
  end

  defp open(conn, path) do
    {:ok, view, _html} = live(conn, path)
    view
  end

  defp stored_searches(%{reader: reader}) do
    search_history_fixture(%{user_id: reader.id, query: @history, results_count: 1})
    popular_search_fixture(%{query: @popular, search_count: 5})
  end

  defp pages(%{author: author, drop: drop}) do
    %{
      home: ~p"/",
      drop: ~p"/d/#{drop.short_id}/#{drop.slug}",
      bookmarks: ~p"/bookmarks",
      profile: ~p"/u/#{author.short_id}/drops"
    }
  end

  defp input(view), do: element(view, @input)

  defp submit(view, query) do
    form = element(view, "#search-overlay form")
    render_submit(form, %{"query" => query})
    redirected_query(view)
  end

  # Where the page went: its path and its query parameters.
  defp redirected_query(view) do
    {to, _flash} = assert_redirect(view)
    uri = URI.parse(to)
    {uri.path, URI.decode_query(uri.query || "")}
  end

  defp await_tracking do
    for pid <- Task.Supervisor.children(ElixirDrops.TaskSupervisor) do
      ref = Process.monitor(pid)

      receive do
        {:DOWN, ^ref, :process, _pid, _reason} -> :ok
      end
    end
  end

  defp history(user) do
    query =
      from(h in SearchHistory,
        where: h.user_id == ^user.id,
        select: {h.query, h.results_count}
      )

    query |> Repo.all() |> Enum.sort()
  end

  defp popularity(phrase) do
    query = from(p in PopularSearch, where: p.query == ^phrase, select: p.search_count)
    Repo.one(query)
  end

  defp survives_every_event(conn, drop, extra) do
    view = open(conn, ~p"/d/#{drop.short_id}/#{drop.slug}")
    pid = view.pid

    events =
      [
        {"focus_search_input", %{"value" => ""}},
        {"load_suggestions", %{"query" => "zz"}},
        {"load_navbar_suggestions", %{"query" => "zz"}},
        {"blur_search_input", %{"value" => "zz"}},
        {"clear_search", %{}},
        {"close_search_overlay", %{}}
      ] ++ extra

    for {event, params} <- events do
      render_hook(view, event, params)
      assert view.pid == pid
      assert Process.alive?(pid), "#{event} ended the page's process"
      assert render(view) =~ "Shown Drop Title", "#{event} no longer shows the Drop"
    end
  end

  test "signed out: the Drop page survives every search event", %{conn: conn, drop: drop} do
    survives_every_event(conn, drop, [])
  end

  test "signed in: the Drop page survives every search event", context do
    entry =
      search_history_fixture(%{user_id: context.reader.id, query: @history, results_count: 1})

    conn = sign_in_user(context.conn, context.reader)
    survives_every_event(conn, context.drop, [{"delete_search_history", %{"id" => entry.id}}])
  end

  test "submit from the Drop page, bookmarks and the public profile goes to the home search",
       context do
    pages = pages(context)
    signed_in = sign_in_user(context.conn, context.reader)

    visits = [
      {context.conn, pages.drop},
      {context.conn, pages.profile},
      {signed_in, pages.drop},
      {signed_in, pages.bookmarks},
      {signed_in, pages.profile}
    ]

    for {conn, path} <- visits do
      view = open(conn, path)
      assert submit(view, "  ecto query  ") == {"/", %{"q" => "ecto query"}}, path

      blank = open(conn, path)
      assert submit(blank, "   ") == {"/", %{}}, path
      await_tracking()
    end
  end

  test "choosing a suggestion goes to the home search", context do
    stored_searches(context)
    pages = pages(context)
    signed_in = sign_in_user(context.conn, context.reader)

    visits = [
      {context.conn, pages.drop, @popular},
      {context.conn, pages.profile, @popular},
      {signed_in, pages.drop, @history},
      {signed_in, pages.bookmarks, @history},
      {signed_in, pages.profile, @history}
    ]

    for {conn, path, phrase} <- visits do
      view = open(conn, path)
      view |> input() |> render_focus()
      view |> element(@options, phrase) |> render_click()
      assert redirected_query(view) == {"/", %{"q" => phrase}}, path
      await_tracking()
    end
  end

  defp shows_and_hides(view, path, phrase) do
    refute has_element?(view, @options), path

    view |> input() |> render_focus()
    assert has_element?(view, @options, phrase), "focus on #{path}"

    view |> input() |> render_blur()
    refute has_element?(view, @options), "blur on #{path}"

    view |> input() |> render_change(%{"query" => "zz"})
    assert has_element?(view, @options, phrase), "typing on #{path}"

    render_hook(view, "close_search_overlay", %{})
    refute has_element?(view, @options), "close on #{path}"
  end

  test "signed in: focus and typing show history, blur and close hide it", context do
    stored_searches(context)
    conn = sign_in_user(context.conn, context.reader)

    for {_name, path} <- pages(context) do
      view = open(conn, path)
      shows_and_hides(view, path, @history)
    end
  end

  test "signed out: focus and typing show popular searches, blur and close hide them",
       context do
    stored_searches(context)
    pages = pages(context)

    for path <- [pages.home, pages.drop, pages.profile] do
      view = open(context.conn, path)
      shows_and_hides(view, path, @popular)
    end
  end

  test "deleting a history entry removes it from the mobile suggestions", context do
    conn = sign_in_user(context.conn, context.reader)

    for {_name, path} <- pages(context) do
      search_history_fixture(%{user_id: context.reader.id, query: @history, results_count: 1})
      view = open(conn, path)
      view |> input() |> render_focus()

      view
      |> element("#mobile-search-dropdown button[aria-label$='#{@history}']")
      |> render_click()

      refute has_element?(view, @options, @history), path
      assert history(context.reader) == [], path
    end
  end

  # What the browser sends after two typed letters fills the field and shows
  # the suggestions; the clear button then appears.
  defp clears_in_place(view, path) do
    render_hook(view, "load_navbar_suggestions", %{"query" => "zz"})
    assert has_element?(view, "#{@input}[value='zz']"), path
    assert has_element?(view, @options, @popular), path

    view
    |> element("#mobile-search-input button[aria-label='Clear search']")
    |> render_click()

    assert has_element?(view, "#{@input}[value='']"), "field not emptied on #{path}"
    refute has_element?(view, @options), "suggestions not hidden on #{path}"
    refute_redirected(view)
  end

  test "clear empties the field on the Drop page and bookmarks and stays there", context do
    popular_search_fixture(%{query: @popular, search_count: 5})
    pages = pages(context)
    signed_in = sign_in_user(context.conn, context.reader)

    view = open(context.conn, pages.drop)
    clears_in_place(view, pages.drop)
    assert render(view) =~ "Shown Drop Title"

    # The desktop search: Escape in the field, then its clear button.
    desktop = "#desktop-search-query"

    view |> element(desktop) |> render_change(%{"query" => "zz"})
    assert has_element?(view, "#navbar-search-dropdown")
    render_hook(view, "close_search_overlay", %{})
    refute has_element?(view, "#navbar-search-dropdown")

    view
    |> element("#desktop-search-input button[aria-label='Clear search']")
    |> render_click()

    assert has_element?(view, "#{desktop}[value='']")
    assert render(view) =~ "Shown Drop Title"

    saved = open(signed_in, pages.bookmarks)
    clears_in_place(saved, pages.bookmarks)
  end

  defp listed_drops(view) do
    ~r/id="drop-([0-9a-f]{8}-[0-9a-f-]{27})"/
    |> Regex.scan(render(view), capture: :all_but_first)
    |> List.flatten()
  end

  test "clear on a public profile leaves its Drops search alone", context do
    popular_search_fixture(%{query: @popular, search_count: 5})
    %{author: author} = context
    drop_fixture(%Drop{}, author, %{title: "zzalpha one"})
    drop_fixture(%Drop{}, author, %{title: "zzalpha two"})

    view = open(context.conn, ~p"/u/#{author.short_id}/drops?q=zzalpha")
    before = listed_drops(view)
    assert length(before) == 2

    clears_in_place(view, "the public profile")

    assert listed_drops(view) == before
    assert has_element?(view, "#profile-drops-search-query[value='zzalpha']")
  end

  # Three Drops the home page finds, one it does not list because its image is
  # still pending, and the setup's Drop, which does not match.
  defp searchable_drops(%{author: author}) do
    for name <- ~w(one two three) do
      drop_fixture(%Drop{}, author, %{title: "zzfeed #{name}"})
    end

    drop_fixture(%Drop{}, author, %{
      title: "zzfeed pending",
      screenshot: %{internal_url: nil, meta_url: nil, status: :pending}
    })
  end

  test "a submitted search is recorded once with the home page's result count of 3 or 0",
       context do
    searchable_drops(context)
    pages = pages(context)
    conn = sign_in_user(context.conn, context.reader)

    home = open(conn, ~p"/?q=zzfeed")
    html = render(home)
    for name <- ~w(one two three), do: assert(html =~ "zzfeed #{name}")
    refute html =~ "zzfeed pending"

    for path <- [pages.drop, pages.bookmarks, pages.profile], query <- ["ZzFeed", "zznothing"] do
      view = open(conn, path)
      submit(view, "  #{query} ")
      await_tracking()
    end

    expected = List.duplicate({"ZzFeed", 3}, 3) ++ List.duplicate({"zznothing", 0}, 3)
    assert history(context.reader) == Enum.sort(expected)
    assert popularity("zzfeed") == 3
    assert popularity("zznothing") == 3
  end

  test "an anonymous submitted search counts toward popularity only", context do
    pages = pages(context)

    for path <- [pages.drop, pages.profile] do
      view = open(context.conn, path)
      submit(view, "  ZzAnonymous ")
      blank = open(context.conn, path)
      submit(blank, "   ")
      await_tracking()
    end

    assert popularity("zzanonymous") == 2
    assert Repo.aggregate(SearchHistory, :count) == 0
    assert Repo.aggregate(PopularSearch, :count) == 1
  end

  test "the recorded result count stops at 100", context do
    for number <- 1..101 do
      drop_fixture(%Drop{}, context.author, %{title: "zzmany #{number}"})
    end

    conn = sign_in_user(context.conn, context.reader)
    view = open(conn, ~p"/d/#{context.drop.short_id}/#{context.drop.slug}")
    submit(view, "zzmany")
    await_tracking()

    assert history(context.reader) == [{"zzmany", 100}]
  end

  # Passes before the change too: the own Drops page keeps its own handling.
  test "the own Drops page keeps its search within the profile", context do
    stored_searches(context)
    conn = sign_in_user(context.conn, context.reader)

    view = open(conn, ~p"/profile")
    shows_and_hides(view, "/profile", @history)

    view |> input() |> render_focus()

    view
    |> element("#mobile-search-dropdown button[aria-label$='#{@history}']")
    |> render_click()

    refute has_element?(view, @options, @history)

    assert submit(view, "  ecto  ") == {"/profile", %{"q" => "ecto"}}
    await_tracking()

    searching = open(conn, ~p"/profile?q=ecto")
    render_hook(searching, "clear_search", %{})
    assert_patch(searching, ~p"/profile")
  end
end
