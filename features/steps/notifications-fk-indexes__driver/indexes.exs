Application.ensure_all_started(:postgrex)
Application.ensure_all_started(:ecto_sql)

{:ok, _pid} = ElixirDrops.Repo.start_link(pool: DBConnection.ConnectionPool, pool_size: 1)

%{rows: rows} =
  ElixirDrops.Repo.query!("""
  SELECT a.attname
  FROM pg_index i
  JOIN pg_class c ON c.oid = i.indrelid
  JOIN pg_namespace n ON n.oid = c.relnamespace
  JOIN pg_attribute a ON a.attrelid = c.oid AND a.attnum = i.indkey[0]
  WHERE c.relname = 'notifications'
    AND n.nspname = current_schema()
    AND NOT i.indisprimary
  ORDER BY a.attname
  """)

for [name] <- rows, do: IO.puts("INDEXED " <> name)
IO.puts("LISTED #{length(rows)}")
