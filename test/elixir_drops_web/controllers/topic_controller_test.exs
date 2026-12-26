defmodule ElixirDropsWeb.TopicControllerTest do
  use ElixirDropsWeb.ConnCase, async: true

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures

  alias ElixirDrops.Drops.Drop

  setup do
    %{user: user_fixture()}
  end

  describe "GET /tags/:tag" do
    test "lists published Drops of the topic, newest first", %{conn: conn, user: user} do
      older = seed(user, ["elixir"], :completed, -300)
      newer = seed(user, ["elixir", "otp"], :skipped, -200)
      pending = seed(user, ["elixir"], :pending, -100)
      failed = seed(user, ["elixir"], :failed, -50)
      other = seed(user, ["ecto"], :completed, -10)

      document = topic_document(conn, "elixir")

      links = Floki.attribute(document, "li a", "href")
      assert links == ["/d/#{newer.short_id}/#{newer.slug}", "/d/#{older.short_id}/#{older.slug}"]

      for hidden <- [pending, failed, other] do
        refute Floki.text(document) =~ hidden.title
      end
    end

    test "names the topic in its title, description and canonical link", %{
      conn: conn,
      user: user
    } do
      seed(user, ["elixir"], :completed, 0)

      document = topic_document(conn, "elixir")

      assert Floki.attribute(document, "link[rel=canonical]", "href") == [url(~p"/tags/elixir")]
      assert element_text(document, "title") =~ "elixir drops"
      assert [description] = Floki.attribute(document, "meta[name=description]", "content")
      assert description =~ "elixir"
    end

    test "answers not found for a topic without a published Drop", %{conn: conn, user: user} do
      seed(user, ["pending-only"], :pending, 0)
      seed(user, ["elixir"], :completed, 0)

      for path <- ["/tags/unknown", "/tags/pending-only", "/tags/Elixir", "/tags/%00"] do
        assert_error_sent 404, fn -> get(conn, path) end
      end
    end

    test "does not query more for more Drops", %{conn: conn, user: user} do
      seed(user, ["elixir"], :completed, 0)
      {page, small} = count_queries(fn -> get(conn, ~p"/tags/elixir") end)
      assert page.status == 200

      for offset <- 1..10, do: seed(user_fixture(), ["elixir"], :completed, -offset)
      {_page, large} = count_queries(fn -> get(conn, ~p"/tags/elixir") end)

      assert small > 0
      assert large == small
    end
  end

  defp topic_document(conn, tag) do
    conn
    |> get(~p"/tags/#{tag}")
    |> html_response(200)
    |> Floki.parse_document!()
  end

  defp element_text(document, selector) do
    document
    |> Floki.find(selector)
    |> Floki.text()
  end

  defp seed(user, tags, status, seconds_offset) do
    %Drop{}
    |> drop_fixture(user, %{tags: tags, screenshot: %{status: status}})
    |> update_drop_inserted_at(seconds_offset)
  end

  # Counts only the queries of this test's process, which also serves the request.
  defp count_queries(fun) do
    counter = :counters.new(1, [])
    test_process = self()
    handler_id = {__MODULE__, test_process}

    :telemetry.attach(
      handler_id,
      [:elixir_drops, :repo, :query],
      fn _event, _measurements, _metadata, nil ->
        if self() == test_process, do: :counters.add(counter, 1, 1)
      end,
      nil
    )

    result = fun.()
    :telemetry.detach(handler_id)

    {result, :counters.get(counter, 1)}
  end
end
