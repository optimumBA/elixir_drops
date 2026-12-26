defmodule RelatedDropsOnDropPages.RelatedDropsTest do
  # Counts SQL queries via global telemetry.
  use ElixirDropsWeb.ConnCase, async: false

  import ElixirDrops.AccountsFixtures

  alias ElixirDrops.Accounts.User
  alias ElixirDrops.Drops
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Repo

  @base ~N[2026-06-01 12:00:00]

  setup do
    %{
      author: user_fixture(%{github_username: "source_author"}),
      peer: user_fixture(%{github_username: "related_author"})
    }
  end

  test "list_related_drops excludes self and unpublished Drops and preloads user", %{
    author: author,
    peer: peer
  } do
    assert_related_exported()

    source = seed(author, "GenServer state", ["otp"], :completed, 1)
    completed = seed(peer, "OTP completed tip", ["otp"], :completed, 2)
    skipped = seed(peer, "OTP skipped tip", ["otp"], :skipped, 3)
    _pending = seed(peer, "OTP pending tip", ["otp"], :pending, 4)
    _failed = seed(peer, "OTP failed tip", ["otp"], :failed, 5)

    {results, queries} = record_queries(fn -> apply(Drops, :list_related_drops, [source, 3]) end)

    ids = Enum.map(results, & &1.id)
    assert Enum.sort(ids) == Enum.sort([completed.id, skipped.id])
    refute source.id in ids

    for item <- results do
      assert %User{github_username: "related_author"} = item.user
    end

    assert write_queries(queries) == [], "list_related_drops must not perform database writes"
  end

  test "list_related_drops ranks shared-tag and lexical matches deterministically and caps at limit",
       %{author: author, peer: peer} do
    assert_related_exported()

    source =
      seed(author, "GenServer timeout", ["elixir", "otp"], :completed, 10,
        body: "Handling GenServer timeout in OTP."
      )

    two_tag = seed(peer, "Two tag match", ["elixir", "otp"], :completed, 1)
    one_tag = seed(peer, "One tag match", ["elixir"], :completed, 2)

    lexical_only =
      seed(peer, "GenServer timeout in Elixir OTP", [], :completed, 3,
        body: "Handling GenServer timeout with Elixir and OTP."
      )

    _unrelated =
      seed(peer, "CSS grid layout", ["css"], :completed, 20,
        body: "Styling columns in browsers."
      )

    results = apply(Drops, :list_related_drops, [source, 3])
    assert Enum.map(results, & &1.id) == [two_tag.id, one_tag.id, lexical_only.id]

    lex_source =
      seed(author, "Phoenix channels", [], :completed, 30, body: "Realtime messaging.")

    high_rank =
      seed(peer, "Phoenix channels guide", [], :completed, 31,
        body: "Using Phoenix channels for realtime updates."
      )

    older_low =
      seed(peer, "Realtime notes", [], :completed, 32, body: "Using Phoenix channels.")

    tie_one =
      seed(peer, "Realtime notes", [], :completed, 33, body: "Using Phoenix channels.")

    tie_two =
      seed(peer, "Realtime notes", [], :completed, 33, body: "Using Phoenix channels.")

    expected_ties = Enum.sort_by([tie_one, tie_two], & &1.id, :desc)
    expected_all = [high_rank] ++ expected_ties ++ [older_low]

    assert Enum.map(apply(Drops, :list_related_drops, [lex_source, 4]), & &1.id) ==
             Enum.map(expected_all, & &1.id)

    assert Enum.map(apply(Drops, :list_related_drops, [lex_source, 2]), & &1.id) ==
             Enum.map(Enum.take(expected_all, 2), & &1.id)

    assert Enum.map(apply(Drops, :list_related_drops, [lex_source]), & &1.id) ==
             Enum.map(Enum.take(expected_all, 3), & &1.id)
  end

  test "list_related_drops never pads with unrelated Drops", %{author: author, peer: peer} do
    assert_related_exported()

    source =
      seed(author, "Zigler NIFs", ["zigler"], :completed, 1,
        body: "Compiling Zig functions inside Elixir."
      )

    _unrelated_one =
      seed(peer, "CSS grid layout", ["css"], :completed, 10,
        body: "Styling columns in browsers."
      )

    _unrelated_two =
      seed(peer, "PostgreSQL vacuum tuning", ["postgres"], :completed, 11,
        body: "Autovacuum thresholds for busy tables."
      )

    _unrelated_three =
      seed(peer, "Docker multi-stage builds", ["docker"], :completed, 12,
        body: "Keeping container images slim."
      )

    assert apply(Drops, :list_related_drops, [source, 3]) == []

    only_match = seed(peer, "Zigler memory safety", ["zigler"], :completed, 2)
    assert Enum.map(apply(Drops, :list_related_drops, [source, 3]), & &1.id) == [only_match.id]

    second_match = seed(peer, "Zigler dirty schedulers", ["zigler"], :completed, 3)

    assert Enum.map(apply(Drops, :list_related_drops, [source, 3]), & &1.id) == [
             second_match.id,
             only_match.id
           ]
  end

  test "GET /d/:short_id renders #related-drops when matches exist and omits it when none match",
       %{conn: conn, author: author, peer: peer} do
    source =
      seed(author, "Supervisor restart strategies", ["otp"], :completed, 1,
        body: "Choose the right restart strategy."
      )

    related =
      seed(peer, "DynamicSupervisor child specs", ["otp"], :completed, 2,
        body:
          "Use **temporary restarts** for workers.\n\n```elixir\nDynamicSupervisor.start_child(MySup, child)\n```"
      )

    lonely =
      seed(author, "Quantum entanglement notes", ["quantum"], :completed, 3,
        body: "Completely isolated topic."
      )

    {resp, queries} = record_queries(fn -> get(conn, "/d/#{source.short_id}/#{source.slug}") end)
    html = html_response(resp, 200)
    doc = Floki.parse_document!(html)

    assert write_queries(queries) == [], "GET /d/:short_id must not perform unauthenticated writes"

    assert [section] = Floki.find(doc, "section#related-drops")
    section_text = Floki.text(section)
    assert section_text =~ "Related Drops"

    assert [link] = Floki.find(section, ~s(a[href="/d/#{related.short_id}/#{related.slug}"]))
    assert String.trim(Floki.text(link)) == related.title
    assert section_text =~ "Use temporary restarts for workers."
    refute section_text =~ "**"
    refute section_text =~ "```"
    assert section_text =~ peer.github_username

    {body_pos, _} = :binary.match(html, ~s(id="drop-body"))
    {related_pos, _} = :binary.match(html, ~s(id="related-drops"))
    {newsletter_pos, _} = :binary.match(html, ~s(id="drop-newsletter-form"))

    assert body_pos < related_pos and related_pos < newsletter_pos,
           "#related-drops must appear between #drop-body and #drop-newsletter-form"

    lonely_html = conn |> get("/d/#{lonely.short_id}/#{lonely.slug}") |> html_response(200)
    lonely_doc = Floki.parse_document!(lonely_html)
    assert Floki.find(lonely_doc, "#related-drops") == []
    refute lonely_html =~ ~s(id="related-drops")
  end

  test "query count of list_related_drops and GET /d/:short_id does not grow with the number of Drops",
       %{conn: conn, author: author, peer: peer} do
    assert_related_exported()

    source = seed(author, "Scale benchmark source", ["scale-topic"], :completed, 1)
    seed_scale(peer, 1..5)

    {small_list, small_list_queries} =
      record_queries(fn -> apply(Drops, :list_related_drops, [source, 3]) end)

    {small_conn, small_page_queries} =
      record_queries(fn -> get(conn, "/d/#{source.short_id}/#{source.slug}") end)

    seed_scale(peer, 6..50)

    {large_list, large_list_queries} =
      record_queries(fn -> apply(Drops, :list_related_drops, [source, 3]) end)

    {large_conn, large_page_queries} =
      record_queries(fn -> get(conn, "/d/#{source.short_id}/#{source.slug}") end)

    assert length(small_list) == 3
    assert length(large_list) == 3

    assert small_conn
           |> html_response(200)
           |> Floki.parse_document!()
           |> Floki.find("#related-drops a[href^=\"/d/\"]")
           |> length() == 3

    assert large_conn
           |> html_response(200)
           |> Floki.parse_document!()
           |> Floki.find("#related-drops a[href^=\"/d/\"]")
           |> length() == 3

    assert length(small_list_queries) > 0

    assert length(large_list_queries) <= length(small_list_queries),
           "list_related_drops queries grew: #{length(small_list_queries)} -> #{length(large_list_queries)}"

    assert length(small_page_queries) > 0

    assert length(large_page_queries) <= length(small_page_queries),
           "GET /d/:short_id queries grew: #{length(small_page_queries)} -> #{length(large_page_queries)}"
  end

  defp assert_related_exported do
    assert Code.ensure_loaded?(Drops)

    assert function_exported?(Drops, :list_related_drops, 2),
           "ElixirDrops.Drops.list_related_drops/2 must be exported"

    assert function_exported?(Drops, :list_related_drops, 1),
           "ElixirDrops.Drops.list_related_drops/1 must default limit to 3"
  end

  defp seed_scale(user, range) do
    for n <- range do
      seed(user, "Scale match #{n}", ["scale-topic"], :completed, n + 10)
      seed(user, "Scale unrelated #{n}", ["other-topic-#{n}"], :completed, n + 100)
    end
  end

  defp seed(user, title, tags, status, minutes, opts \\ []) do
    body = Keyword.get(opts, :body, "Plain words.")

    {:ok, drop} =
      Drops.create_drop(%Drop{}, user, %{
        title: title,
        body: body,
        tags: tags,
        screenshot: %{status: status}
      })

    drop
    |> Ecto.Changeset.change(inserted_at: NaiveDateTime.add(@base, minutes * 60))
    |> Repo.update!()
  end

  defp record_queries(fun) do
    id = "related-drops-queries-#{System.unique_integer([:positive])}"
    agent = start_supervised!(Supervisor.child_spec({Agent, fn -> [] end}, id: id))

    :telemetry.attach(
      id,
      [:elixir_drops, :repo, :query],
      fn _event, _measurements, metadata, pid ->
        Agent.update(pid, fn acc -> [metadata.query | acc] end)
      end,
      agent
    )

    try do
      result = fun.()
      queries = Agent.get(agent, &Enum.reverse/1)
      {result, queries}
    after
      :telemetry.detach(id)
    end
  end

  defp write_queries(queries) do
    Enum.filter(queries, fn query ->
      is_binary(query) and Regex.match?(~r/^\s*(INSERT|UPDATE|DELETE)\b/i, query)
    end)
  end
end
