defmodule DropTagsAndTopicPages.NormalizeTest do
  use ElixirDrops.DataCase, async: false

  import ElixirDrops.AccountsFixtures

  alias ElixirDrops.Drops
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Repo

  test "create and update store or reject the tag lists" do
    cases = "DROP_TAG_CASES" |> System.fetch_env!() |> Jason.decode!()
    assert cases != []
    user = user_fixture()

    for {%{"typed" => typed, "stored" => stored}, index} <- Enum.with_index(cases) do
      title = "Tag case #{index}"
      attrs = %{title: title, body: "Plain words.", tags: typed}
      created = Drops.create_drop(%Drop{}, user, attrs)

      {:ok, existing} =
        Drops.create_drop(%Drop{}, user, %{
          title: "Existing #{index}",
          body: "Plain words.",
          tags: ["before"]
        })

      assert stored_tags(existing.short_id) == ["before"]
      updated = Drops.update_drop(existing, user, %{tags: typed})

      if stored do
        assert {:ok, drop} = created, "create with #{inspect(typed)}"
        assert stored_tags(drop.short_id) == stored, "create with #{inspect(typed)}"
        assert {:ok, updated_drop} = updated, "update with #{inspect(typed)}"
        assert stored_tags(existing.short_id) == stored, "update with #{inspect(typed)}"

        assert {:ok, _drop} = Drops.update_drop(updated_drop, user, %{title: "Retitled"})
        assert stored_tags(existing.short_id) == stored, "a title change keeps the tags"
      else
        assert {:error, changeset} = created, "create must reject #{inspect(typed)}"
        assert changeset.errors[:tags], "error on :tags for #{inspect(typed)}"
        assert %{rows: [[0]]} = Repo.query!("SELECT count(*) FROM drops WHERE title = $1", [title])
        assert {:error, _changeset} = updated, "update must reject #{inspect(typed)}"
        assert stored_tags(existing.short_id) == ["before"]
      end
    end
  end

  defp stored_tags(short_id) do
    %{rows: [[tags]]} = Repo.query!("SELECT tags FROM drops WHERE short_id = $1", [short_id])
    tags
  end
end
