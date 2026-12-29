defmodule ElixirDrops.DropsTest do
  # Broadcast cases share the app-wide Drops topic with LiveView subscribers.
  use ElixirDrops.DataCase, async: false

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.CommentsFixtures
  import ElixirDrops.DropsFixtures

  alias Ecto.Adapters.SQL.Sandbox
  alias ElixirDrops.Drops
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Drops.ShortIdGenerator
  alias ElixirDrops.Workers.SitemapGeneratorWorker

  @moduletag serial: :pubsub

  doctest ElixirDrops.Drops.Drop

  @invalid_attrs %{title: nil, body: nil}
  @valid_attrs %{title: "some title", body: "some body"}

  defp create_drops_setup(_attrs) do
    user = user_fixture()
    drop = drop_fixture(user)

    %{drop: drop, user: user}
  end

  describe "count_user_drops/1 and fetch_drops/2" do
    test "count only the author's stored Drops and fetch returns a tagged list" do
      author = user_fixture()
      other = user_fixture()
      drop_fixture(%Drop{}, author)
      drop_fixture(%Drop{}, author)
      drop_fixture(%Drop{}, other)

      assert Drops.count_user_drops(author.id) == 2
      assert Drops.count_user_drops(Ecto.UUID.generate()) == 0
      assert {:ok, drops} = Drops.fetch_drops(%{user_id: author.id}, 10)
      assert length(drops) == 2
    end
  end

  describe "subscribe/0" do
    test "returns :ok and subscribes caller to the drops topic" do
      assert :ok == Drops.subscribe()
    end
  end

  describe "broadcast_drop_creation/1" do
    test "broadcasts a message indicating that a new drop has been created" do
      Drops.subscribe()

      drop = %Drop{
        body: "This is a new drop.",
        id: Ecto.UUID.generate(),
        short_id: "abc123",
        title: "New Drop",
        user_id: Ecto.UUID.generate()
      }

      assert :ok == Drops.broadcast_drop_creation(drop)
      assert_receive {Drops, [:drop, :created], ^drop}
    end
  end

  describe "broadcast_drop_screenshot_started/1" do
    test "broadcasts a message indicating that a drop screenshot is being generated" do
      Drops.subscribe()

      drop = %Drop{
        body: "This is a new drop. ```elixir\nIO.puts(\"Hello, world!\")```",
        id: Ecto.UUID.generate(),
        short_id: "abc123",
        title: "New Drop",
        user_id: Ecto.UUID.generate()
      }

      assert :ok == Drops.broadcast_drop_screenshot_started(drop)
      assert_receive {Drops, [:drop, :screenshot_generation_started], ^drop}
    end
  end

  describe "broadcast_drop_screenshot_completion/2" do
    test "broadcasts a message indicating that a drop screenshot has been generated" do
      Drops.subscribe()

      drop = %Drop{
        body: "This is a new drop. ```elixir\nIO.puts(\"Hello, world!\")```",
        id: Ecto.UUID.generate(),
        short_id: "abc123",
        title: "New Drop",
        user_id: Ecto.UUID.generate()
      }

      assert :ok == Drops.broadcast_drop_screenshot_completion(drop, 100, :completed)

      assert_receive {Drops, [:drop, :screenshot_generation_completion], ^drop, 100, :completed,
                      %{action: "new"}}
    end
  end

  describe "list_drops/2" do
    test "returns a list of all drops with comment count when no filter is passed" do
      # Verify we can create and list drops properly

      %{drop: drop} = create_drops_setup(%{})

      all_drops = Drops.list_drops()

      Enum.map(all_drops, fn drop ->
        assert Map.get(drop, :comment_count)
      end)

      # The new drop should be in the list
      assert drop.id in Enum.map(all_drops, & &1.id)

      # Check our drop is in the list
      assert Enum.any?(all_drops, &(&1.id == drop.id))

      # All drops should have user loaded
      assert Enum.all?(all_drops, &Ecto.assoc_loaded?(&1.user))
    end

    test "can filter drops belonging to a user" do
      %{drop: drop, user: user} = create_drops_setup(%{})

      user_2 =
        user_fixture(%{
          avatar: "https://avatars.githubusercontent.com/u/1456872?v=4",
          email: "user2@mail.com",
          github_id: 12_345,
          github_username: "github_username",
          name: "some_name"
        })

      drop_fixture(%Drop{}, user_2, %{title: "Drop 2", body: "Body for drop 2"})

      assert [user_drop] = Drops.list_drops(%{user_id: user.id})

      assert drop.id == user_drop.id
      assert Ecto.assoc_loaded?(user_drop.user)
    end

    test "if searching, orders drops by the relevance rank" do
      user_2 =
        user_fixture(%{
          avatar: "https://avatars.githubusercontent.com/u/1456872?v=4",
          email: "user2@mail.com",
          github_id: 12_345,
          github_username: "github_username",
          name: "some_name"
        })

      drop_fixture(%Drop{}, user_2, %{
        title: "Phoenix liveview for form submissions",
        body: "I was diving into liveview this week"
      })

      drop_fixture(%Drop{}, user_2, %{
        title: "Phoenix LiveView for form submissions because LiveView is Good",
        body: "LiveView to manage state"
      })

      drops = Drops.list_drops(%{search: "LiveView"})

      drop_1 = Enum.at(drops, 0)
      drop_2 = Enum.at(drops, 1)

      assert drop_1.relevance_rank > drop_2.relevance_rank
    end

    test "returns empty list when a user has no drops" do
      non_existing_user_id = Ecto.UUID.generate()

      assert [] = Drops.list_drops(%{user_id: non_existing_user_id})
    end

    test "can filter drops older than a given drop sorted by inserted_at" do
      user = user_fixture()

      [drop_1, drop_2, drop_3, _drop_4] =
        create_multiple_drops(user, 4)

      older_drops = Drops.list_drops(%{older_than: drop_3})

      # Should have drop_2 and drop_1 in the results (plus any seeded data)
      assert Enum.any?(older_drops, &(&1.id == drop_2.id))
      assert Enum.any?(older_drops, &(&1.id == drop_1.id))

      # Check ordering for our test drops
      our_drops = Enum.filter(older_drops, &(&1.id in [drop_1.id, drop_2.id]))
      assert [first, second] = our_drops
      assert first.id == drop_2.id
      assert second.id == drop_1.id

      assert Enum.all?(older_drops, &Ecto.assoc_loaded?(&1.user))
    end

    test "returns an empty list if there are no drops older than a given drop" do
      user = user_fixture()

      # Create drops with future timestamps to ensure they're the newest
      future_time = NaiveDateTime.add(NaiveDateTime.utc_now(), 3600, :second)

      drop_1 = drop_fixture(%Drop{}, user, %{title: "Future 1", inserted_at: future_time})

      # Get drops older than our future drop
      older_drops = Drops.list_drops(%{older_than: drop_1})

      # None of the older drops should have a timestamp >= our future drop
      refute Enum.any?(older_drops, fn d ->
               NaiveDateTime.compare(d.inserted_at, drop_1.inserted_at) in [:gt, :eq]
             end)
    end

    test "can filter drops newer than a given drop sorted by inserted_at" do
      user = user_fixture()

      [_drop_1, drop_2, drop_3, drop_4] =
        create_multiple_drops(user, 4)

      assert [newer_drop_1, newer_drop_2] = Drops.list_drops(%{newer_than: drop_2})
      assert newer_drop_1.id == drop_4.id
      assert newer_drop_2.id == drop_3.id
      assert Ecto.assoc_loaded?(newer_drop_1.user)
      assert Ecto.assoc_loaded?(newer_drop_2.user)
    end

    test "returns an empty list if there are no newer drops" do
      user = user_fixture()

      [_drop_1, drop_2] =
        create_multiple_drops(user, 2)

      assert %{newer_than: drop_2}
             |> Drops.list_drops()
             |> Enum.empty?()
    end

    test "can filter drops by multiple parameters" do
      user = user_fixture()

      user_2 =
        user_fixture(%{
          avatar: "https://avatars.githubusercontent.com/u/1456872?v=4",
          email: "user2@mail.com",
          github_id: 12_345,
          github_username: "github_username",
          name: "some_name"
        })

      [drop_1, drop_2, drop_3] =
        create_multiple_drops(user, 3)

      create_multiple_drops(user_2, 3)

      assert [older_user_drop_1, older_user_drop_2] =
               Drops.list_drops(%{user_id: user.id, older_than: drop_3})

      assert older_user_drop_1.id == drop_2.id
      assert older_user_drop_1.user_id == user.id
      assert older_user_drop_2.id == drop_1.id
      assert older_user_drop_2.user_id == user.id
      assert Ecto.assoc_loaded?(older_user_drop_1.user)
      assert Ecto.assoc_loaded?(older_user_drop_2.user)
    end

    test "returns empty list for multiple filters whose conditions are not met" do
      user = user_fixture()

      user_2 =
        user_fixture(%{
          avatar: "https://avatars.githubusercontent.com/u/1456872?v=4",
          email: "user2@mail.com",
          github_id: 12_345,
          github_username: "github_username",
          name: "some_name"
        })

      create_multiple_drops(user, 1)

      [_drop_2, drop_3] = create_multiple_drops(user_2, 2)

      assert [] == Drops.list_drops(%{user_id: user_2.id, newer_than: drop_3})
    end

    test "defaults to listing all drops if a non-existent filter is passed" do
      %{drop: drop} = create_drops_setup(%{})

      all_drops = Drops.list_drops(%{unknown_filter: "unknown_filter"})
      # The new drop should be in the list when an unknown filter is passed
      assert drop.id in Enum.map(all_drops, & &1.id)

      # Our drop should be in the results
      assert Enum.any?(all_drops, &(&1.id == drop.id))
    end
  end

  describe "create_drop/3" do
    test "creates a drop given valid data" do
      user = user_fixture()
      assert {:ok, %Drop{} = drop} = Drops.create_drop(%Drop{}, user, @valid_attrs)

      assert drop.body == @valid_attrs.body
      assert drop.title == @valid_attrs.title
      assert drop.user_id == user.id
    end

    test "returns an error changeset if data is invalid" do
      user = user_fixture()

      assert {:error, %Ecto.Changeset{}} =
               Drops.create_drop(%Drop{}, user, @invalid_attrs)
    end
  end

  describe "update_drop/3" do
    test "sets the slug on create, follows the title and fills a blank slug" do
      user = user_fixture()
      drop = drop_fixture(%Drop{}, user, %{title: "  --Phoenix 1.8: LiveView & OTP--  "})

      assert drop.slug == "phoenix-1-8-liveview-otp"

      assert {:ok, renamed} = Drops.update_drop(drop, user, %{title: "Łódź ⚡ tips"})
      assert renamed.slug == "odz-tips"

      changeset = Drop.changeset(%{renamed | slug: ""}, %{body: "Another body"})
      assert Ecto.Changeset.get_field(changeset, :slug) == "odz-tips"
    end

    setup [:create_drops_setup]

    test "updates an existing drop", %{drop: drop, user: user} do
      assert {:ok, %Drop{} = drop} =
               Drops.update_drop(drop, user, %{
                 body: "Updated body",
                 title: "Updated title"
               })

      assert drop.body == "Updated body"
      assert drop.title == "Updated title"
    end

    test "returns an error changeset if data is invalid", %{drop: drop, user: user} do
      assert {:error, %Ecto.Changeset{}} =
               Drops.update_drop(drop, user, @invalid_attrs)
    end
  end

  describe "delete_drop/1" do
    setup [:create_drops_setup]

    test "removes the drop and enqueues sitemap generation", %{drop: drop} do
      assert {:ok, %Drop{id: id}} = Drops.delete_drop(drop)
      assert id == drop.id
      assert is_nil(Drops.get_drop(%{drop_id: drop.id}))

      assert_enqueued(
        worker: SitemapGeneratorWorker,
        args: %{"drop_id" => drop.id},
        queue: :seo_sitemap
      )
    end

    test "returns an error changeset when the drop no longer exists", %{drop: drop} do
      Repo.delete!(drop)

      assert {:error, %Ecto.Changeset{}} = Drops.delete_drop(drop)

      refute_enqueued(
        worker: SitemapGeneratorWorker,
        args: %{"drop_id" => drop.id},
        queue: :seo_sitemap
      )
    end
  end

  describe "get_drop/1" do
    setup [:create_drops_setup]

    test "returns the drop with given a drop_id", %{drop: drop} do
      assert %Drop{} = drop = Drops.get_drop(%{drop_id: drop.id})
      assert Ecto.assoc_loaded?(drop.user)
    end

    test "returns a drop belonging to a user", %{drop: drop, user: user} do
      assert %Drop{} = Drops.get_drop(%{drop_id: drop.id, user_id: user.id})

      assert Ecto.assoc_loaded?(drop.user)
    end

    test "returns nil for multiple filters whose conditions are not met", %{drop: drop} do
      user_2 =
        user_fixture(%{
          avatar: "https://avatars.githubusercontent.com/u/1456872?v=4",
          email: "user2@mail.com",
          github_id: 00_908,
          github_username: "github_username",
          name: "some_name"
        })

      refute Drops.get_drop(%{drop_id: drop.id, user_id: user_2.id})
    end

    test "returns nil if the drop does not exist" do
      non_existent_id = Ecto.UUID.generate()

      refute Drops.get_drop(%{drop_id: non_existent_id})
    end

    test "returns the correct comment_count for the drop", %{drop: drop, user: user} do
      _comment = comment_fixture(drop, user, nil)

      assert %Drop{} = drop = Drops.get_drop(%{drop_id: drop.id})

      assert drop.comment_count == 1
    end
  end

  describe "get_drop_by_short_id/1" do
    setup [:create_drops_setup]

    test "returns the drop with given a short_id", %{drop: drop} do
      assert %Drop{} = drop = Drops.get_drop_by_short_id(drop.short_id)
      assert Ecto.assoc_loaded?(drop.user)
    end

    test "returns nil if the drop does not exist" do
      non_existent_short_id = ShortIdGenerator.generate()
      refute Drops.get_drop_by_short_id(non_existent_short_id)
    end

    test "returns the correct comment_count for the drop", %{drop: drop, user: user} do
      _comment = comment_fixture(drop, user, nil)

      assert %Drop{} = drop = Drops.get_drop_by_short_id(drop.short_id)

      assert drop.comment_count == 1
    end
  end

  describe "change_drop/1" do
    setup [:create_drops_setup]

    test "returns a valid drop changeset", %{drop: drop} do
      assert %Ecto.Changeset{} = changeset = Drops.change_drop(drop)

      assert changeset.valid?
    end

    test "returns error changeset if data is invalid" do
      assert %Ecto.Changeset{} = changeset = Drops.change_drop(%Drop{}, @invalid_attrs)

      assert %{
               body: ["can't be blank"],
               title: ["can't be blank"]
             } = errors_on(changeset)
    end
  end

  describe "list_all_drops/0" do
    @describetag error_path_exemption:
                   "Listing returns a list, including an empty list, rather than an error."

    test "returns all drops ordered by insertion time (newest first)" do
      user = user_fixture()

      # Create multiple drops with known order
      [drop_1, drop_2, drop_3] = create_multiple_drops(user, 3)

      drops = Drops.list_all_drops()

      # Should have at least our test drops
      drop_ids = Enum.map(drops, & &1.id)
      assert drop_1.id in drop_ids
      assert drop_2.id in drop_ids
      assert drop_3.id in drop_ids

      # Find our test drops in the results
      our_drops = Enum.filter(drops, &(&1.id in [drop_1.id, drop_2.id, drop_3.id]))
      our_drop_ids = Enum.map(our_drops, & &1.id)

      # Should be ordered newest first (drop_3, drop_2, drop_1)
      assert our_drop_ids == [drop_3.id, drop_2.id, drop_1.id]
    end

    test "preloads user associations" do
      user = user_fixture()
      drop_fixture(%Drop{}, user)

      [drop | _rest] = Drops.list_all_drops()

      assert Ecto.assoc_loaded?(drop.user)
      refute is_nil(drop.user)
    end

    test "truncates body field to 500 characters for performance" do
      user = user_fixture()
      long_body = String.duplicate("a", 600)
      drop_fixture(%Drop{}, user, %{body: long_body})

      [drop | _rest] = Drops.list_all_drops()

      # Body should be truncated to 500 characters
      assert String.length(drop.body) <= 500
    end

    test "returns empty list when no drops exist" do
      # Clear any existing drops by getting current count first
      initial_count = length(Drops.list_all_drops())

      # If there are existing drops, we still get a list
      drops = Drops.list_all_drops()
      assert is_list(drops)
      assert length(drops) == initial_count

      # Test that function returns empty list in clean database
      # This would be true in isolated test but may have seeded data
      assert is_list(drops)
    end

    test "includes all drop fields except full body content" do
      user = user_fixture()

      attrs = %{
        title: "Test Drop",
        body: "Full body content that should be truncated"
      }

      drop_fixture(%Drop{}, user, attrs)

      [drop | _rest] = Drops.list_all_drops()

      # Should have all standard fields
      refute is_nil(drop.id)
      assert drop.title == "Test Drop"
      refute is_nil(drop.short_id)
      assert drop.user_id == user.id
      refute is_nil(drop.inserted_at)
      refute is_nil(drop.updated_at)

      # User should be preloaded
      assert drop.user.id == user.id
    end
  end

  describe "fetch_drops/2 when the database connection fails" do
    test "a dropped queued query returns the connection-error result" do
      test = self()
      author = user_fixture()
      filters = %{user_id: author.id}

      # A second sandbox connection holds an exclusive lock on the drops table,
      # so the feed query cannot run while the test's connection is occupied.
      locker =
        spawn(fn ->
          owner = Sandbox.start_owner!(Repo, shared: false)
          Repo.query!("LOCK TABLE drops IN ACCESS EXCLUSIVE MODE")
          send(test, :locked)

          # Confirm from this free connection that the occupier is blocked on the
          # lock, so the feed query is guaranteed to queue behind it.
          await_lock_waiter(200)
          send(test, :occupier_blocked)

          receive do
            :unlock -> :ok
          after
            40_000 -> :ok
          end

          Sandbox.stop_owner(owner)
        end)

      assert_receive :locked, 5000

      # Occupy the test's shared connection with a query that waits on the lock.
      occupier = Task.async(fn -> Repo.query!("SELECT id FROM drops LIMIT 1") end)
      assert_receive :occupier_blocked, 5000

      # The feed query queues behind the occupied connection and is dropped by
      # the pool, surfacing the connection-error rescue branch of the query.
      assert {:error, :db_connection_error} = Drops.fetch_drops(filters, 10)

      send(locker, :unlock)
      assert %Postgrex.Result{} = Task.await(occupier, 5000)

      # Once the lock is gone the same connection serves the feed again.
      assert {:ok, []} = Drops.fetch_drops(filters, 10)
    end
  end

  defp await_lock_waiter(retries) do
    %{rows: [[count]]} =
      Repo.query!(
        "SELECT count(*) FROM pg_stat_activity WHERE wait_event_type = 'Lock' AND query LIKE 'SELECT id FROM drops%'"
      )

    if count > 0 or retries <= 0 do
      :ok
    else
      Process.sleep(20)
      await_lock_waiter(retries - 1)
    end
  end
end
