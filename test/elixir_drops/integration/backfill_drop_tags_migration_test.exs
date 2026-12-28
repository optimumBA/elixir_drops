defmodule ElixirDrops.BackfillDropTagsMigrationTest do
  use ElixirDropsWeb.ConnCase, async: true

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures

  alias Ecto.Migration.Runner
  alias ElixirDrops.Drops
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.DropTags
  alias ElixirDrops.Repo
  alias ElixirDrops.Repo.Migrations.BackfillDropTags
  alias ElixirDrops.SitemapTags

  unless Code.ensure_loaded?(BackfillDropTags) do
    [migration_path] = Path.wildcard("priv/repo/migrations/*_backfill_drop_tags.exs")
    Code.require_file(migration_path)
  end

  setup do
    %{user: user_fixture()}
  end

  describe "topics/0" do
    test "returns the 10 ordered valid topics with keywords" do
      topics = BackfillDropTags.topics()

      assert Enum.map(topics, &elem(&1, 0)) == [
               "liveview",
               "oban",
               "credo",
               "ecto",
               "phoenix",
               "otp",
               "testing",
               "deployment",
               "tooling",
               "elixir"
             ]

      assert Enum.all?(topics, fn {tag, keywords} ->
               DropTags.valid?(tag) and keywords != []
             end)
    end
  end

  describe "tags_for/2" do
    test "prioritizes title over body in topic order, deduplicates, and caps at three tags" do
      assert BackfillDropTags.tags_for(
               "ecto's foreign_key_constraint/3",
               "Repo.update_all/3 PostgreSQL"
             ) == ["ecto"]

      assert BackfillDropTags.tags_for(
               "Use iodata",
               "LiveView Oban Credo Ecto Phoenix"
             ) == ["elixir", "liveview", "oban"]

      assert BackfillDropTags.tags_for(
               "LiveView Phoenix",
               "LiveView Ecto GenServer"
             ) == ["liveview", "phoenix", "ecto"]

      assert BackfillDropTags.tags_for(
               "Trapping exits GenServer",
               "ExUnit GitHub Actions"
             ) == ["otp", "testing", "deployment"]

      assert BackfillDropTags.tags_for("OptimumCredo", "mix xref") == ["credo", "tooling"]
    end

    test "returns empty list when keywords are missing or not bounded" do
      partial_tags =
        BackfillDropTags.tags_for("Vector selector MYEcto desktop assets", "plugin process")

      assert partial_tags == []
      refute "ecto" in partial_tags
      refute "otp" in partial_tags
      refute "phoenix" in partial_tags
      assert BackfillDropTags.tags_for("Admit when wrong", "Short note") == []
      assert BackfillDropTags.tags_for(nil, nil) == []
    end
  end

  describe "up/0" do
    test "backfills untagged drops once and preserves tagged, unmatched, and other columns", %{
      user: user
    } do
      untagged =
        drop_fixture(%Drop{}, user, %{
          title: "Trapping exits",
          body: "Use GenServer and ExUnit"
        })

      already_tagged =
        drop_fixture(%Drop{}, user, %{
          title: "LiveView Phoenix",
          body: "Oban and Ecto",
          tags: ["custom-tag"]
        })

      unmatched =
        drop_fixture(%Drop{}, user, %{
          title: "Admit when wrong",
          body: "Short note about habits"
        })

      unpublished =
        drop_fixture(%Drop{}, user, %{
          title: "Oban queues",
          body: "Configure Oban",
          screenshot: %{status: :pending}
        })

      run_migration(:up)

      reloaded_untagged = Repo.get!(Drop, untagged.id)
      reloaded_tagged = Repo.get!(Drop, already_tagged.id)
      reloaded_unmatched = Repo.get!(Drop, unmatched.id)
      reloaded_unpublished = Repo.get!(Drop, unpublished.id)

      assert reloaded_untagged.tags == ["otp", "testing"]
      assert reloaded_untagged.title == untagged.title
      assert reloaded_untagged.body == untagged.body
      assert reloaded_untagged.slug == untagged.slug
      assert reloaded_untagged.short_id == untagged.short_id
      assert reloaded_untagged.inserted_at == untagged.inserted_at
      assert reloaded_untagged.updated_at == untagged.updated_at

      assert reloaded_tagged.tags == ["custom-tag"]
      assert reloaded_unmatched.tags == []
      assert reloaded_unpublished.tags == ["oban"]

      run_migration(:up)

      assert Repo.get!(Drop, untagged.id).tags == ["otp", "testing"]
      assert Repo.get!(Drop, already_tagged.id).tags == ["custom-tag"]
      assert Repo.get!(Drop, unmatched.id).tags == []
      assert Repo.get!(Drop, unpublished.id).tags == ["oban"]
      assert Repo.aggregate(Drop, :count, :id) == 4
    end

    test "refreshes search_vector so search matches backfilled tags", %{user: user} do
      drop =
        drop_fixture(%Drop{}, user, %{
          title: "Use iodata",
          body: "Avoid copying binaries in loops"
        })

      assert Drops.list_drops(%{user_id: user.id, search: "elixir"}) == []

      run_migration(:up)

      results = Drops.list_drops(%{user_id: user.id, search: "elixir"})
      assert Enum.map(results, & &1.id) == [drop.id]
    end

    test "populates topic pages, published tags, and sitemap topic urls", %{
      conn: conn,
      user: user
    } do
      older =
        %Drop{}
        |> drop_fixture(user, %{
          title: "Use iodata",
          body: "Avoid copying binaries",
          screenshot: %{status: :completed}
        })
        |> update_drop_inserted_at(-300)

      newer =
        %Drop{}
        |> drop_fixture(user, %{
          title: "Pattern matching",
          body: "Use defguard",
          screenshot: %{status: :skipped}
        })
        |> update_drop_inserted_at(-100)

      pending =
        drop_fixture(%Drop{}, user, %{
          title: "Oban workers",
          body: "Schedule with Oban",
          screenshot: %{status: :pending}
        })

      run_migration(:up)

      document =
        conn
        |> get(~p"/tags/elixir")
        |> html_response(200)
        |> Floki.parse_document!()

      assert Floki.attribute(document, "li a", "href") == [
               "/d/#{newer.short_id}/#{newer.slug}",
               "/d/#{older.short_id}/#{older.slug}"
             ]

      assert Floki.attribute(document, "link[rel=canonical]", "href") == [url(~p"/tags/elixir")]
      refute Floki.text(document) =~ pending.title

      assert_error_sent 404, fn -> get(conn, ~p"/tags/oban") end
      assert_error_sent 404, fn -> get(conn, ~p"/tags/unknown") end

      assert "elixir" in Drops.list_published_tags()
      refute "oban" in Drops.list_published_tags()
      assert url(~p"/tags/elixir") in SitemapTags.topic_urls()
      refute url(~p"/tags/oban") in SitemapTags.topic_urls()

      drop_document =
        conn
        |> get(~p"/d/#{newer.short_id}/#{newer.slug}")
        |> html_response(200)
        |> Floki.parse_document!()

      assert Floki.attribute(drop_document, ~s|a[href="/tags/elixir"]|, "href") == [
               "/tags/elixir"
             ]
    end
  end

  describe "down/0" do
    test "returns ok and keeps backfilled and author tags", %{user: user} do
      backfilled =
        drop_fixture(%Drop{}, user, %{
          title: "Use GenServer",
          body: "Supervisor trees"
        })

      authored =
        drop_fixture(%Drop{}, user, %{
          title: "Custom note",
          body: "Short note",
          tags: ["author-tag"]
        })

      run_migration(:up)
      assert BackfillDropTags.down() == :ok
      run_migration(:down)

      assert Repo.get!(Drop, backfilled.id).tags == ["otp"]
      assert Repo.get!(Drop, authored.id).tags == ["author-tag"]
    end
  end

  defp run_migration(operation) do
    Runner.run(Repo, Repo.config(), 0, BackfillDropTags, :forward, operation, operation,
      log: false
    )
  end
end
