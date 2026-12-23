defmodule ElixirDrops.DropsSearchTest do
  use ElixirDrops.DataCase, async: true

  import Ecto.Query
  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures

  alias ElixirDrops.Drops
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Repo

  describe "search functionality" do
    test "returns an empty list for a missing match" do
      user = user_fixture()
      drop_fixture(%Drop{}, user, %{title: "Elixir", body: "Phoenix content"})

      assert Drops.list_drops(%{user_id: user.id, search: "nonexistenttoken"}) == []
    end

    test "filters drops correctly by search query" do
      user = user_fixture()

      # Create drops with specific content for testing
      {:ok, matching_drop} =
        Drops.create_drop(%Drop{}, user, %{
          title: "Phoenix Tutorial",
          body: "Learning Phoenix framework"
        })

      {:ok, _non_matching_drop} =
        Drops.create_drop(%Drop{}, user, %{
          title: "Random Drop",
          body: "Not related content"
        })

      # Test search filtering
      search_results = Drops.list_drops(%{user_id: user.id, search: "phoenix"})

      # Should only return the matching drop
      assert length(search_results) == 1
      assert hd(search_results).id == matching_drop.id
      assert hd(search_results).title == "Phoenix Tutorial"

      # Test that both drops exist without search
      all_drops = Drops.list_drops(%{user_id: user.id})
      assert length(all_drops) == 2
    end

    test "case insensitive search works" do
      user = user_fixture()

      {:ok, drop} =
        Drops.create_drop(%Drop{}, user, %{
          title: "Phoenix Tutorial",
          body: "Learning Phoenix"
        })

      # Test different cases
      for query <- ["phoenix", "Phoenix", "PHOENIX"] do
        results = Drops.list_drops(%{user_id: user.id, search: query})
        assert length(results) == 1
        assert hd(results).id == drop.id
      end
    end

    test "filters drops correctly using drop_fixture (like LiveView test)" do
      user = user_fixture()

      # Create drops using the same method as the failing LiveView test
      _matching_drop =
        drop_fixture(%Drop{}, user, %{title: "Phoenix Tutorial", body: "Learning Phoenix"})

      _non_matching_drop =
        drop_fixture(%Drop{}, user, %{title: "Random Drop", body: "Not related"})

      # Test search filtering
      search_results = Drops.list_drops(%{user_id: user.id, search: "phoenix"})

      # Should only return the matching drop
      assert length(search_results) == 1
      assert hd(search_results).title == "Phoenix Tutorial"

      # Test that both drops exist without search
      all_drops = Drops.list_drops(%{user_id: user.id})
      assert length(all_drops) == 2
    end

    test "orders search results by rank desc, inserted_at desc, id desc and pages without skips" do
      user = user_fixture()
      epoch = ~N[2026-01-01 00:00:00]

      create_at = fn title, body, offset_seconds ->
        drop = drop_fixture(%Drop{}, user, %{title: title, body: body})
        inserted_at = NaiveDateTime.add(epoch, offset_seconds)

        query = from(d in Drop, where: d.id == ^drop.id)
        {1, nil} = Repo.update_all(query, set: [inserted_at: inserted_at])

        %{drop | inserted_at: inserted_at}
      end

      groups = [
        {"zebra zebra zebra", "plain notes", 6, 0},
        {"zebra", "plain notes", 6, 1000},
        {"plain", "zebra notes", 6, 2000}
      ]

      expected_ids =
        Enum.flat_map(groups, fn {title, body, count, base} ->
          drops =
            for index <- 0..(count - 1) do
              create_at.(title, body, base + div(index, 3) * 60)
            end

          drops
          |> Enum.sort_by(&{NaiveDateTime.diff(&1.inserted_at, epoch), &1.id}, :desc)
          |> Enum.map(& &1.id)
        end)

      batch_1 = Drops.list_drops(%{user_id: user.id, search: "zebra"}, 7)
      last_1 = List.last(batch_1)

      batch_2 =
        Drops.list_drops(
          %{
            user_id: user.id,
            search: "zebra",
            search_after: {last_1.relevance_rank, last_1.inserted_at, last_1.id, "zebra"}
          },
          7
        )

      last_2 = List.last(batch_2)

      batch_3 =
        Drops.list_drops(
          %{
            user_id: user.id,
            search: "zebra",
            search_after: {last_2.relevance_rank, last_2.inserted_at, last_2.id, "zebra"}
          },
          7
        )

      assert Enum.map(batch_1 ++ batch_2 ++ batch_3, & &1.id) == expected_ids
    end

    test "ignores the removed :relevance_rank filter" do
      user = user_fixture()
      for _i <- 1..3, do: drop_fixture(%Drop{}, user, %{title: "zebra", body: "plain notes"})

      results =
        Drops.list_drops(
          %{user_id: user.id, search: "zebra", relevance_rank: {0.0, "zebra"}},
          10
        )

      assert length(results) == 3
    end
  end
end
