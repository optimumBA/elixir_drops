defmodule FixSponsorsPageCtaAndAnalytics.JourneyTest do
  # Walks from a Drop page to the sponsors page by keyboard and prints what is
  # visible there; the step file asserts the expected values.
  use ElixirDropsWeb.FeatureCase, async: false

  alias ElixirDrops.Drops.Drop
  alias PhoenixTest.Playwright.Frame

  @moduletag :feature
  @moduletag timeout: 90_000
  @viewports [{390, 844}, {1280, 800}]
  @footer_link ~s(role=link[name="Sponsorship"])

  test "observes the sponsors journey", %{conn: conn} do
    drop = drop_fixture(%Drop{}, user_fixture(), %{title: "Sponsor inquiry journey drop"})
    session = visit(conn, "/")

    unwrap(session, fn %{frame_id: frame} ->
      rows =
        for {width, height} <- @viewports do
          resize_window(session, width, height)
          visit(session, "/d/#{drop.short_id}")
          open_sponsorship_by_keyboard(frame)
          Map.put(observe(frame), "viewport", [width, height])
        end

      IO.puts("SPONSORS_JOURNEY " <> Jason.encode!(rows))
    end)
  end

  defp open_sponsorship_by_keyboard(frame) do
    {:ok, _} = Frame.wait_for_selector(frame, %{selector: @footer_link, timeout: 5_000})

    focused =
      Frame.evaluate(
        frame,
        """
        (async () => {
          const deadline = performance.now() + 4000;
          const connected = () =>
            window.liveSocket?.isConnected() === true && !!document.querySelector('.phx-connected');
          while (!connected() && performance.now() < deadline) {
            await new Promise(resolve => setTimeout(resolve, 50));
          }
          const links = [...document.querySelectorAll('footer a')]
            .filter(a => a.textContent.trim() === 'Sponsorship');
          if (!connected() || links.length !== 1) return false;
          links[0].focus();
          return document.activeElement === links[0] && links[0].checkVisibility();
        })()
        """,
        timeout: 5_000
      )

    assert focused == true, "the footer Sponsorship link did not take keyboard focus"
    {:ok, _} = Frame.press(frame, ":focus", "Enter")
  end

  defp observe(frame) do
    Frame.evaluate(
      frame,
      """
      (async () => {
        const deadline = performance.now() + 4000;
        while (!(location.pathname === '/sponsors' && document.querySelector('main h1'))
               && performance.now() < deadline) {
          await new Promise(resolve => setTimeout(resolve, 50));
        }
        const main = document.querySelector('main');
        const visible = el => {
          const box = el.getBoundingClientRect();
          return el.checkVisibility() && box.width > 0 && box.height > 0
            && box.left >= -1 && box.right <= innerWidth + 1;
        };
        return {
          path: location.pathname,
          text: main.innerText.split(/\\s+/).join(' '),
          mailto: [...main.querySelectorAll('a[href^="mailto:"]')]
            .filter(visible)
            .map(a => ({href: a.getAttribute('href'), text: a.innerText.trim()})),
          overflow: document.documentElement.scrollWidth > innerWidth + 1
        };
      })()
      """,
      timeout: 6_000
    )
  end
end
