defmodule ElixirDrops.DropsFeedQueryTest do
  @moduledoc """
  Negative and author-scoping cases of the contributor-listing feed query:
  the failed-query results of `fetch_drops/2` and `list_drops/2`, and that the
  feed and its search only ever return the requested contributor's Drops.
  """
  use ElixirDrops.DataCase, async: true

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures

  alias ElixirDrops.Drops
  alias ElixirDrops.Drops.Drop

  describe "author scoping" do
    test "the feed and its search cannot show other authors' Drops" do
      author = user_fixture()
      rival = user_fixture()

      own_match = drop_fixture(%Drop{}, author, %{title: "Author elixir tip"})
      own_other = drop_fixture(%Drop{}, author, %{title: "Author phoenix tip"})
      _rival_match = drop_fixture(%Drop{}, rival, %{title: "Rival elixir tip"})

      assert {:ok, listed} = Drops.fetch_drops(%{user_id: author.id}, 10)

      listed_ids =
        listed
        |> Enum.map(& &1.id)
        |> Enum.sort()

      assert listed_ids == Enum.sort([own_match.id, own_other.id])

      assert {:ok, searched} = Drops.fetch_drops(%{user_id: author.id, search: "elixir"}, 10)
      assert Enum.map(searched, & &1.id) == [own_match.id]
    end

    test "an empty search term lists the contributor's Drops unfiltered" do
      author = user_fixture()
      drop_fixture(%Drop{}, author, %{title: "Author elixir tip"})

      assert {:ok, [_drop]} = Drops.fetch_drops(%{user_id: author.id, search: ""}, 10)
    end
  end

  describe "failed listing" do
    test "a query without a sandbox owner reports the failure instead of rows" do
      test = self()

      # A process that owns no sandbox connection cannot run the feed query;
      # fetch_drops reports the failure and list_drops degrades to an empty list.
      spawn(fn ->
        send(test, {:results, Drops.fetch_drops(%{}, 10), Drops.list_drops(%{}, 10)})
      end)

      assert_receive {:results, {:error, :db_ownership_error}, []}, 15_000
    end
  end
end
