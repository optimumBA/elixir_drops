defmodule ElixirdropsSponsorsPage20261121.JourneyTest do
  use ElixirDropsWeb.FeatureCase, async: false

  alias ElixirDrops.Drops.Drop
  alias PhoenixTest.Playwright.Frame

  @moduletag :feature
  @moduletag timeout: 90_000
  @viewports [{390, 844}, {1280, 800}]
  @connected "window.liveSocket?.isConnected() === true && !!document.querySelector('.phx-connected')"

  test "anonymous visitor reaches the sponsors page from a Drop page", %{conn: conn} do
    user = user_fixture()
    drop = drop_fixture(%Drop{}, user, %{title: "Sponsors journey drop"})
    session = visit(conn, "/")

    unwrap(session, fn %{frame_id: frame} ->
      handle = contact_handle(frame)

      rows =
        for {width, height} <- @viewports do
          resize_window(session, width, height)
          visit(session, "/d/#{drop.short_id}")
          wait_for_connected(frame)

          {:ok, _} = Frame.click(frame, "footer a[href='/sponsors']", %{timeout: 5_000})
          observed = observe(frame, handle)
          Map.merge(observed, %{"viewport" => [width, height]})
        end

      IO.puts("SPONSORS_EVIDENCE " <> Jason.encode!(rows))

      for row <- rows do
        [width, height] = row["viewport"]
        label = "#{width}x#{height}: #{Jason.encode!(row)}"
        assert row["path"] == "/sponsors", label
        assert row["width"] == width, label
        assert row["h1Visible"] == true, label
        assert row["figures"] >= 3, label
        assert row["figuresVisible"] == row["figures"], label
        assert row["externalLinks"] == 1 and row["contactLinks"] == 1, label
        assert row["contactVisible"] == true, label
        assert row["footerLinkVisible"] == true, label
        assert row["overflow"] == false, label
      end
    end)
  end

  # The product contact is the account the site already publishes as twitter:site.
  defp contact_handle(frame) do
    handle =
      Frame.evaluate(
        frame,
        "document.querySelector('meta[name=\"twitter:site\"]')?.getAttribute('content') ?? null"
      )

    assert is_binary(handle), "homepage has no twitter:site meta content"
    handle |> String.trim_leading("@") |> String.downcase()
  end

  defp wait_for_connected(frame) do
    result =
      Frame.evaluate(
        frame,
        """
        (async () => {
          const ready = () => #{@connected};
          const deadline = performance.now() + 4000;
          while (!ready() && performance.now() < deadline) await new Promise(resolve => setTimeout(resolve, 50));
          return ready() ? 'ok' : location.href;
        })()
        """,
        timeout: 5_000
      )

    assert result == "ok", "Drop page did not connect: #{inspect(result)}"
  end

  defp observe(frame, handle) do
    Frame.evaluate(
      frame,
      """
      (async () => {
        const deadline = performance.now() + 4000;
        while (location.pathname !== '/sponsors' && performance.now() < deadline) {
          await new Promise(resolve => setTimeout(resolve, 50));
        }
        const main = document.querySelector('main');
        const h1 = main ? main.querySelector('h1') : null;
        const figures = main ? [...main.querySelectorAll('figure')] : [];
        const external = main ? [...main.querySelectorAll('a')].filter(a => a.origin !== location.origin) : [];
        const contact = external.filter(a => a.pathname.replace(/^\\/+|\\/+$/g, '').toLowerCase() === #{Jason.encode!(handle)});
        const footer = document.querySelector("footer a[href='/sponsors']");
        const inside = el => {
          const r = el.getBoundingClientRect();
          return el.checkVisibility() && r.width > 0 && r.height > 0 && r.left >= -1 && r.right <= innerWidth + 1;
        };
        return {
          path: location.pathname,
          width: innerWidth,
          h1Visible: !!h1 && h1.checkVisibility(),
          figures: figures.length,
          figuresVisible: figures.filter(inside).length,
          externalLinks: external.length,
          contactLinks: contact.length,
          contactVisible: contact.length === 1 && contact[0].checkVisibility(),
          footerLinkVisible: !!footer && footer.checkVisibility(),
          overflow: document.documentElement.scrollWidth > innerWidth + 1
        };
      })()
      """,
      timeout: 6_000
    )
  end
end
