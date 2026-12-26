defmodule DropTagsAndTopicPages.StorageTest do
  use ElixirDrops.DataCase, async: false

  import ElixirDrops.AccountsFixtures

  alias ElixirDrops.Drops
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Repo

  test "tags is a non-null array column with an empty default and a GIN index" do
    assert :tags in Drop.__schema__(:fields)

    %{rows: rows} =
      Repo.query!("""
      SELECT data_type, is_nullable, column_default FROM information_schema.columns
      WHERE table_schema = current_schema() AND table_name = 'drops' AND column_name = 'tags'
      """)

    assert [["ARRAY", "NO", default]] = rows
    assert is_binary(default), "tags has no database default"
    assert %{rows: [[[]]]} = Repo.query!("SELECT #{default}")

    %{rows: indexes} = Repo.query!("SELECT indexdef FROM pg_indexes WHERE tablename = 'drops'")

    assert Enum.any?(indexes, fn [definition] -> definition =~ ~r/USING gin \(tags\b/ end),
           "no GIN index on tags: #{inspect(indexes)}"
  end

  test "full-text search finds a Drop by its tag at weight B" do
    user = user_fixture()

    {:ok, tagged} =
      Drops.create_drop(%Drop{}, user, %{
        title: "Supervision basics",
        body: "Plain words only.",
        tags: ["genserver", "phoenix-liveview"]
      })

    {:ok, _other} =
      Drops.create_drop(%Drop{}, user, %{
        title: "Another note",
        body: "Other plain words.",
        tags: ["ecto"]
      })

    assert found("genserver") == [tagged.id]
    assert found("phoenix-liveview") == [tagged.id]

    assert %{rows: [[true, false]]} =
             Repo.query!(
               """
               SELECT ts_filter(search_vector, '{b}') @@ websearch_to_tsquery('english', $2),
                      ts_filter(search_vector, '{a}') @@ websearch_to_tsquery('english', $2)
               FROM drops WHERE short_id = $1
               """,
               [tagged.short_id, "genserver"]
             )

    {:ok, _updated} = Drops.update_drop(tagged, user, %{tags: ["telemetry"]})
    assert found("genserver") == []
    assert found("telemetry") == [tagged.id]
  end

  defp found(query), do: Enum.map(Drops.list_drops(%{search: query}, 10), & &1.id)
end
