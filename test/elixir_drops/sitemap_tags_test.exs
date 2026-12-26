defmodule ElixirDrops.SitemapTagsTest do
  # Writes the shared sitemap file.
  use ElixirDrops.DataCase, async: false
  use ElixirDropsWeb, :verified_routes

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures

  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Sitemap

  setup do
    path = Path.join([:code.priv_dir(:elixir_drops), "static", "sitemap.xml"])
    on_exit(fn -> File.rm(path) end)

    %{user: user_fixture()}
  end

  describe "generate_full/0 topics" do
    test "lists each tag of published Drops once and no other", %{user: user} do
      drop_fixture(%Drop{}, user, %{tags: ["elixir", "otp"]})
      drop_fixture(%Drop{}, user, %{tags: ["elixir"], screenshot: %{status: :skipped}})
      drop_fixture(%Drop{}, user, %{tags: ["pending-only"], screenshot: %{status: :pending}})
      drop_fixture(%Drop{}, user, %{tags: ["failed-only"], screenshot: %{status: :failed}})

      assert topic_locs() == [url(~p"/tags/elixir"), url(~p"/tags/otp")]
    end
  end

  defp topic_locs do
    {:ok, path} = Sitemap.generate_full()

    ~r{<loc>([^<]*/tags/[^<]*)</loc>}
    |> Regex.scan(File.read!(path), capture: :all_but_first)
    |> List.flatten()
  end
end
