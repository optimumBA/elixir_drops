defmodule ElixirDropsWeb.DropsListHelperTest do
  @moduledoc """
  The synchronous `load_more/1` path of the shared Drops list helper and the
  empty-batch cursor handling, exercised through the helper's public functions
  with a feed socket and real stored Drops.
  """
  use ElixirDrops.DataCase, async: true

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures

  alias ElixirDrops.Drops.Drop
  alias ElixirDropsWeb.DropsListHelper

  # A minimal feed socket carrying the assigns the helper reads, with the
  # `:drops` stream configured so `stream/3` and `push_event/3` work.
  defp feed_socket(assigns) do
    base =
      Map.merge(
        %{
          __changed__: %{},
          current_user: nil,
          search_query: "",
          page: 1,
          batch_size: 15,
          drop_filters: %{},
          last_drop: nil,
          end_of_timeline?: false,
          loading_more: false,
          drops_empty?: true
        },
        assigns
      )

    %Phoenix.LiveView.Socket{
      assigns: base,
      private: %{lifecycle: %Phoenix.LiveView.Lifecycle{}, live_temp: %{}}
    }
    |> Phoenix.LiveView.stream_configure(:drops, dom_id: &"drop-#{&1.id}")
    |> Phoenix.LiveView.stream(:drops, [])
  end

  describe "load_more/1 (synchronous)" do
    test "a search batch advances the page and sets the relevance cursor" do
      author = user_fixture()
      for _i <- 1..3, do: drop_fixture(%Drop{}, author, %{title: "Zebra elixir"})

      socket =
        feed_socket(%{
          search_query: "elixir",
          drop_filters: %{user_id: author.id, search: "elixir"}
        })

      assert {:noreply, socket} = DropsListHelper.load_more(socket)
      assert socket.assigns.page == 2
      assert socket.assigns.loading_more == false
      # Fewer matching Drops than the batch size ends the feed.
      assert socket.assigns.end_of_timeline? == true
      assert {_rank, _inserted_at, _id, "elixir"} = socket.assigns.search_cursor
    end

    test "an exhausted search feed is not advanced" do
      socket = feed_socket(%{search_query: "elixir", end_of_timeline?: true})
      assert {:noreply, unchanged} = DropsListHelper.load_more(socket)
      assert unchanged.assigns.page == 1
    end

    test "a nil cursor with no search marks the feed ended" do
      socket = feed_socket(%{search_query: "", last_drop: nil})
      assert {:noreply, socket} = DropsListHelper.load_more(socket)
      assert socket.assigns.page == 2
      assert socket.assigns.end_of_timeline? == true
    end

    test "a cursor batch appends the next page of the author's Drops" do
      author = user_fixture()
      drops = create_multiple_drops(author, 3)
      cursor = List.last(drops)

      socket =
        feed_socket(%{
          search_query: "",
          last_drop: cursor,
          drop_filters: %{user_id: author.id}
        })

      assert {:noreply, socket} = DropsListHelper.load_more(socket)
      assert socket.assigns.page == 2
      assert socket.assigns.end_of_timeline? == true
    end
  end

  describe "apply_batch/3" do
    test "an empty batch ends the feed without moving the cursor" do
      socket = feed_socket(%{last_drop: nil})
      updated = DropsListHelper.apply_batch(socket, [], 15)
      assert updated.assigns.end_of_timeline? == true
      assert updated.assigns.loading_more == false
      assert is_nil(updated.assigns.last_drop)
      assert updated.assigns.page == 2
    end
  end
end
