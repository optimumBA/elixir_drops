# Prints what the drops table holds: the slug column and each row's slug.
alias ElixirDrops.Repo

%{rows: column} =
  Repo.query!("""
  SELECT is_nullable FROM information_schema.columns
  WHERE table_schema = current_schema() AND table_name = 'drops' AND column_name = 'slug'
  """)

result =
  case column do
    [] ->
      %{column: false}

    [[nullable]] ->
      %{rows: rows} = Repo.query!("SELECT title, slug FROM drops ORDER BY short_id")
      %{column: true, nullable: nullable, rows: rows}
  end

IO.puts("CDS_STATE " <> Jason.encode!(result))
