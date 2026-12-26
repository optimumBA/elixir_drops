defmodule ElixirDropsWeb.DropLive.RelatedDropsTest do
  use ElixirDropsWeb.ConnCase, async: true

  import ElixirDrops.AccountsFixtures
  import Phoenix.LiveViewTest

  alias ElixirDrops.Drops
  alias ElixirDrops.Drops.Drop

  setup do
    %{
      author: user_fixture(%{github_username: "detail_author"}),
      peer: user_fixture(%{github_username: "detail_peer"})
    }
  end

  describe "/d/:short_id/:slug related drops" do
    test "renders section between body and newsletter with links, plain summaries and author", %{
      conn: conn,
      author: author,
      peer: peer
    } do
      source =
        create_drop(author, "Supervisor restart strategies", ["otp"], :completed,
          body: "Choose the right restart strategy."
        )

      related =
        create_drop(peer, "DynamicSupervisor child specs", ["otp"], :completed,
          body:
            "Use **temporary restarts** for workers.\n\n```elixir\nDynamicSupervisor.start_child(MySup, child)\n```"
        )

      _pending =
        create_drop(peer, "Pending OTP draft", ["otp"], :pending,
          body: "Unpublished pending entry."
        )

      html =
        conn
        |> get(~p"/d/#{source.short_id}/#{source.slug}")
        |> html_response(200)

      doc = Floki.parse_document!(html)

      assert [section] = Floki.find(doc, "section#related-drops")
      section_text = Floki.text(section)
      assert section_text =~ "Related Drops"

      assert [link] = Floki.find(section, ~s(a[href="/d/#{related.short_id}/#{related.slug}"]))

      assert link
             |> Floki.text()
             |> String.trim() == related.title

      assert section_text =~ "Use temporary restarts for workers."
      refute section_text =~ "**"
      refute section_text =~ "```"
      assert section_text =~ peer.github_username
      refute section_text =~ "Pending OTP draft"

      {body_pos, _len} = :binary.match(html, ~s(id="drop-body"))
      {related_pos, _len} = :binary.match(html, ~s(id="related-drops"))
      {newsletter_pos, _len} = :binary.match(html, ~s(id="drop-newsletter-form"))

      assert body_pos < related_pos and related_pos < newsletter_pos

      {:ok, view, _live_html} = live(conn, ~p"/d/#{source.short_id}/#{source.slug}")

      assert has_element?(
               view,
               ~s(section#related-drops a[href="/d/#{related.short_id}/#{related.slug}"]),
               related.title
             )
    end

    test "does not render section when no matches exist", %{conn: conn, author: author} do
      lonely =
        create_drop(author, "Quantum entanglement notes", ["quantum"], :completed,
          body: "Completely isolated topic."
        )

      html =
        conn
        |> get(~p"/d/#{lonely.short_id}/#{lonely.slug}")
        |> html_response(200)

      doc = Floki.parse_document!(html)

      assert Floki.find(doc, "#related-drops") == []
      refute html =~ ~s(id="related-drops")

      {:ok, view, _live_html} = live(conn, ~p"/d/#{lonely.short_id}/#{lonely.slug}")
      refute has_element?(view, "#related-drops")
    end
  end

  defp create_drop(user, title, tags, status, opts) do
    {:ok, drop} =
      Drops.create_drop(%Drop{}, user, %{
        title: title,
        body: Keyword.get(opts, :body, "Plain words."),
        tags: tags,
        screenshot: %{status: status}
      })

    drop
  end
end
