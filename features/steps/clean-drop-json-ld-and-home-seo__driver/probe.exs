mode = List.first(System.argv())
input = Jason.decode!(System.fetch_env!("PROBE_INPUT"))

case mode do
  "json_ld" ->
    drop = %ElixirDrops.Drops.Drop{
      short_id: "probe123",
      title: input["title"],
      body: input["body"],
      inserted_at: ~N[2026-01-01 00:00:00],
      updated_at: ~N[2026-01-01 00:00:00],
      user: %ElixirDrops.Accounts.User{
        name: "Probe Author",
        github_username: "probeauthor",
        avatar: "https://example.com/avatar.png"
      },
      screenshot: nil
    }

    decoded =
      drop
      |> ElixirDrops.StructuredData.generate_drop_json_ld()
      |> Jason.decode!()

    IO.puts(
      "PROBE_JSON:" <>
        Jason.encode!(%{
          description: decoded["description"],
          articleBody: decoded["articleBody"]
        })
    )

  "seo_defaults" ->
    defmodule CleanDropJsonLdAndHomeSeoProbe do
      @endpoint ElixirDropsWeb.Endpoint
      import Phoenix.LiveViewTest

      def extract_tags(attributes) do
        html =
          render_component(&ElixirDropsWeb.SeoMetaTagsComponent.seo_meta_tags/1,
            attributes: attributes
          )

        html
        |> Floki.parse_fragment!()
        |> Floki.find("meta")
        |> Enum.reduce(%{}, fn {"meta", attrs, _children}, acc ->
          attr_map = Map.new(attrs)
          key = attr_map["property"] || attr_map["name"]
          if key, do: Map.put(acc, key, attr_map["content"]), else: acc
        end)
      end
    end

    result = %{
      nil_attributes: CleanDropJsonLdAndHomeSeoProbe.extract_tags(nil),
      canonical_only:
        CleanDropJsonLdAndHomeSeoProbe.extract_tags(%{
          canonical_url: input["canonical_url"]
        })
    }

    IO.puts("PROBE_JSON:" <> Jason.encode!(result))
end
