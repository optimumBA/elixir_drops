defmodule RelatedDropsOnDropPages.BrowserTest do
  use ElixirDropsWeb.FeatureCase, async: false

  alias ElixirDrops.Drops.Drop
  alias PhoenixTest.Playwright.Frame

  @moduletag :feature
  @moduletag timeout: 100_000

  @lib ~S"""
  const live = () => !!document.querySelector('[data-phx-main].phx-connected');
  const visible = (s) => { const el = document.querySelector(s); return !!el && el.checkVisibility(); };
  """

  test "a reader navigates from the homepage to a Drop and follows a Related Drop link", %{
    conn: conn
  } do
    source_author = user_fixture(%{github_username: "journey_author"})
    related_author = user_fixture(%{github_username: "journey_peer"})

    source =
      drop_fixture(%Drop{}, source_author, %{
        title: "Ecto Multi transactions",
        body: "Compose database writes safely with Ecto.Multi.",
        tags: ["ecto"],
        screenshot: %{status: :completed}
      })

    related =
      drop_fixture(%Drop{}, related_author, %{
        title: "Ecto sandbox ownership",
        body: "Use **explicit allowances** in async tests.",
        tags: ["ecto"],
        screenshot: %{status: :completed}
      })

    source_path = "/d/#{source.short_id}/#{source.slug}"
    related_path = "/d/#{related.short_id}/#{related.slug}"
    related_link_selector = ~s(#related-drops a[href="#{related_path}"])

    conn
    |> visit("/")
    |> await("source Drop card on homepage", ~s|live() && visible('a[href="#{source_path}"]')|)
    |> activate(~s(a[href="#{source_path}"]))
    |> await(
      "source Drop page with Related Drops section",
      ~s|location.pathname === '#{source_path}' && live() && visible('#related-drops') && visible('#{related_link_selector}')|
    )
    |> await(
      "Related Drops heading, placement, title, summary and author",
      """
      (() => {
        const body = document.querySelector('#drop-body');
        const section = document.querySelector('#related-drops');
        const newsletter = document.querySelector('#drop-newsletter-form');
        const link = document.querySelector('#{related_link_selector}');
        if (!body || !section || !newsletter || !link) return false;
        const afterBody = !!(body.compareDocumentPosition(section) & Node.DOCUMENT_POSITION_FOLLOWING);
        const beforeNewsletter = !!(section.compareDocumentPosition(newsletter) & Node.DOCUMENT_POSITION_FOLLOWING);
        const text = section.innerText || '';
        return afterBody && beforeNewsletter &&
          text.includes('Related Drops') &&
          link.textContent.trim() === 'Ecto sandbox ownership' &&
          text.includes('Use explicit allowances in async tests.') &&
          !text.includes('**') &&
          text.includes('journey_peer');
      })()
      """
    )
    |> activate(related_link_selector)
    |> await(
      "navigated to the Related Drop page",
      ~s|location.pathname === '#{related_path}' && document.querySelector('h1') && document.querySelector('h1').textContent.trim() === 'Ecto sandbox ownership'|
    )
  end

  defp activate(session, selector) do
    quoted = Jason.encode!(selector)

    session
    |> await("control #{selector}", "visible(#{quoted})")
    |> await(
      "focus on #{selector}",
      "(document.querySelector(#{quoted}).focus(), document.activeElement === document.querySelector(#{quoted}))"
    )
    |> unwrap(&Frame.press(&1.frame_id, selector, "Enter"))
  end

  defp await(session, label, expression) do
    unwrap(session, fn %{frame_id: frame_id} ->
      found? = Enum.any?(1..50, fn _attempt -> holds?(frame_id, expression) end)
      assert found?, "#{label}: never true: #{expression}"
    end)
  end

  defp holds?(frame_id, expression) do
    script = "(() => { #{@lib} return !!(#{expression}); })()"

    if Frame.evaluate(frame_id, script) == true do
      true
    else
      Process.sleep(100)
      false
    end
  rescue
    _error ->
      Process.sleep(100)
      false
  end
end
