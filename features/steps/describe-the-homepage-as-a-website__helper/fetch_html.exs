path = System.fetch_env!("KOGEN_FETCH_PATH")
output_path = System.fetch_env!("KOGEN_FETCH_OUT")

conn = Plug.Test.conn(:get, path)
conn = ElixirDropsWeb.Endpoint.call(conn, ElixirDropsWeb.Endpoint.init([]))

{:ok, document} = Floki.parse_document(conn.resp_body)

scripts =
  document
  |> Floki.find("script")
  |> Enum.map(fn script ->
    type =
      script
      |> Floki.attribute("type")
      |> List.first()

    %{
      "type" => type,
      "content" => Floki.text(script, js: true)
    }
  end)

payload =
  Jason.encode!(%{
    "status" => conn.status,
    "scripts" => scripts
  })

File.write!(output_path, payload)
