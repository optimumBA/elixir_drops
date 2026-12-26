defmodule ElixirDrops.DropTagsTest do
  use ElixirDrops.DataCase, async: true

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures

  alias ElixirDrops.Drops
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Repo

  doctest ElixirDrops.DropTags

  setup do
    %{user: user_fixture()}
  end

  describe "create_drop/3 and update_drop/3 with tags" do
    test "store no tags by default", %{user: user} do
      drop = drop_fixture(user)

      assert Repo.get!(Drop, drop.id).tags == []
    end

    test "store normalized tags, without blanks and duplicates, in order", %{user: user} do
      drop =
        drop_fixture(%Drop{}, user, %{
          tags: ["  Phoenix LiveView ", "ecto_sql", "", "   ", "ECTO SQL", "otp-27"]
        })

      assert Repo.get!(Drop, drop.id).tags == ["phoenix-liveview", "ecto-sql", "otp-27"]

      {:ok, retagged} = Drops.update_drop(drop, user, %{tags: ["Oban", "oban"]})
      assert Repo.get!(Drop, drop.id).tags == ["oban"]

      {:ok, _drop} = Drops.update_drop(retagged, user, %{tags: [""]})
      assert Repo.get!(Drop, drop.id).tags == []
    end

    test "store an empty list for nil", %{user: user} do
      drop = drop_fixture(%Drop{}, user, %{tags: ["oban"]})

      {:ok, _drop} = Drops.update_drop(drop, user, %{tags: nil})

      assert Repo.get!(Drop, drop.id).tags == []
    end

    test "accept five distinct tags of forty characters and refuse a sixth", %{user: user} do
      long = String.duplicate("a", 40)
      five = [long, "b", "c", "d", "e"]
      drop = drop_fixture(%Drop{}, user, %{tags: [long, "b", "c", "d", "e", "B"]})

      assert Repo.get!(Drop, drop.id).tags == five

      assert {:error, changeset} = Drops.update_drop(drop, user, %{tags: ["f" | five]})
      assert errors_on(changeset).tags == ["may have at most 5 tags"]
      assert Repo.get!(Drop, drop.id).tags == five
    end

    test "refuse a tag that is too long or has other characters", %{user: user} do
      for tag <- [String.duplicate("a", 41), "c++", "node.js", "café"] do
        attrs = %{title: "Refused", body: "Plain words.", tags: ["ok", tag]}

        assert {:error, changeset} = Drops.create_drop(%Drop{}, user, attrs)
        assert [message] = errors_on(changeset).tags
        assert message =~ tag
      end

      assert Repo.aggregate(Drop, :count) == 0
    end
  end

  describe "list_drops/2 search" do
    test "finds Drops by tag", %{user: user} do
      tagged = drop_fixture(%Drop{}, user, %{body: "Plain words.", tags: ["genserver"]})
      drop_fixture(%Drop{}, user, %{body: "Plain words.", tags: ["ecto"]})

      assert [found] = Drops.list_drops(%{search: "genserver"}, 10)
      assert found.id == tagged.id
    end
  end
end
