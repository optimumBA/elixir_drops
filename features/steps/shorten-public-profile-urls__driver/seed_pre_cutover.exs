alias ElixirDrops.Repo

now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
{:ok, raw_id} = Ecto.UUID.dump("11111111-1111-4111-8111-111111111111")

{1, _} =
  Repo.insert_all("users", [
    %{
      id: raw_id,
      avatar: "https://avatars.githubusercontent.com/u/901001?v=4",
      email: "existing-contributor@example.com",
      github_id: 901_001,
      github_username: "existing_contributor",
      name: "Existing Contributor",
      inserted_at: now,
      updated_at: now
    }
  ])

IO.puts("SEEDED_PRE_CUTOVER 11111111-1111-4111-8111-111111111111")
