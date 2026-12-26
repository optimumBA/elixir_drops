# Inserts rows with plain column maps, as they exist before the slug column.
alias ElixirDrops.Repo

now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
{:ok, user_id} = Ecto.UUID.dump(Ecto.UUID.generate())

{1, _} =
  Repo.insert_all("users", [
    %{
      id: user_id,
      avatar: "https://avatars.githubusercontent.com/u/7?v=4",
      email: "cds-migration@example.com",
      github_id: 7,
      github_username: "cds_migration",
      name: "Migration Author",
      short_id: "cdsUser1",
      inserted_at: now,
      updated_at: now
    }
  ])

titles =
  "CDS_SLUG_EXAMPLES"
  |> System.fetch_env!()
  |> Jason.decode!()
  |> Enum.map(fn [title, _slug] -> title end)

titles = titles ++ Enum.map(1..200, &"Bulk Drop #{&1}")

rows =
  for {title, index} <- Enum.with_index(titles) do
    {:ok, id} = Ecto.UUID.dump(Ecto.UUID.generate())

    %{
      id: id,
      title: title,
      body: "Body #{index}",
      short_id: "cds#{String.pad_leading(Integer.to_string(index), 5, "0")}",
      user_id: user_id,
      inserted_at: now,
      updated_at: now
    }
  end

{count, _} = Repo.insert_all("drops", rows)
IO.puts("CDS_SEEDED #{count}")
