defmodule SeparateCardMetadataControls.FooterTest do
  use ElixirDropsWeb.FeatureCase, async: false

  import ElixirDrops.CommentsFixtures

  alias ElixirDrops.Drops.Drop
  alias PhoenixTest.Playwright.Frame

  @moduletag :feature
  @moduletag timeout: 90_000

  # Browser-side measurement of one Drop card footer. Returns the boxes and a
  # list of problems; an empty list means the footer is acceptable.
  @measure ~S"""
    const overlaps = (a, b) =>
      a.left < b.right - 0.5 && b.left < a.right - 0.5 && a.top < b.bottom - 0.5 && b.top < a.bottom - 0.5;
    const box = (r) => ({ left: r.left, top: r.top, right: r.right, bottom: r.bottom, width: r.width, height: r.height });
    const measure = () => {
      const problems = [];
      const btn = document.querySelector(BTN);
      if (!btn) return { problems: ['options button missing'] };
      const before = btn.getBoundingClientRect();
      window.scrollBy(0, before.top + before.height / 2 - window.innerHeight / 2);
      const card = btn.closest('.drop-card');
      const meta = card && card.querySelector('.drop-meta');
      if (!meta) return { problems: ['metadata element .drop-meta missing in the card'] };
      const norm = (t) => (t || '').replace(/\s+/g, ' ').trim();
      const b = btn.getBoundingClientRect();
      const m = meta.getBoundingClientRect();
      const style = getComputedStyle(btn);
      const c = card.getBoundingClientRect();
      if (b.left < c.left - 0.5 || b.right > c.right + 0.5) problems.push('options button is clipped outside its card');

      if (document.documentElement.scrollWidth > window.innerWidth) problems.push('page overflows horizontally');
      if (style.display === 'none' || style.visibility !== 'visible' || parseFloat(style.opacity) === 0 || b.width < 20 || b.height < 20) {
        problems.push('options button is not visible: ' + style.display + ' ' + style.visibility + ' ' + style.opacity + ' ' + b.width + 'x' + b.height);
      }
      if (b.left < -0.5 || b.right > window.innerWidth + 0.5) problems.push('options button outside the viewport');
      const top = document.elementFromPoint(b.left + b.width / 2, b.top + b.height / 2);
      if (!top || !(top === btn || btn.contains(top))) problems.push('options button is not clickable, covered by ' + (top ? top.tagName : 'nothing'));

      const intersects = overlaps(m, b);
      if (intersects) problems.push('metadata overlaps options button');
      for (const el of meta.querySelectorAll('*')) {
        let r = el.getBoundingClientRect();
        if (r.width <= 1.5 || r.height <= 1.5) continue;
        r = { left: r.left, top: r.top, right: r.right, bottom: r.bottom };
        for (let n = el.parentElement; n; n = n.parentElement) {
          const cs = getComputedStyle(n);
          if (cs.overflowX !== 'visible' || cs.overflowY !== 'visible') {
            const k = n.getBoundingClientRect();
            r = { left: Math.max(r.left, k.left), top: Math.max(r.top, k.top), right: Math.min(r.right, k.right), bottom: Math.min(r.bottom, k.bottom) };
          }
          if (n === meta) break;
        }
        if (r.right - r.left > 0 && r.bottom - r.top > 0 && overlaps(r, b)) {
          problems.push('metadata content overlaps options button: ' + el.tagName + ' ' + norm(el.textContent).slice(0, 40));
          break;
        }
      }

      const bodyFont = parseFloat(getComputedStyle(card.querySelector('.drop-body') || meta).fontSize);
      const walker = document.createTreeWalker(meta, NodeFilter.SHOW_TEXT);
      for (let node = walker.nextNode(); node; node = walker.nextNode()) {
        const text = norm(node.textContent);
        if (!text) continue;
        const size = parseFloat(getComputedStyle(node.parentElement).fontSize);
        if (text.includes(AUTHOR) && size < bodyFont - 0.01) problems.push('author font ' + size + 'px is below the card body text ' + bodyFont + 'px');
        if (size < 12 - 0.01) problems.push('metadata font ' + size + 'px is below 12px: ' + text.slice(0, 30));
      }

      const labels = (el) => [el.title, el.getAttribute('aria-label')].filter(Boolean).join(' | ');
      const named = [norm(meta.textContent), labels(meta)].concat([...meta.querySelectorAll('[title],[aria-label]')].map(labels)).join(' | ');
      if (!named.includes(AUTHOR)) problems.push('full author name is not readable from the metadata text or accessible name');
      if (!new RegExp('(^|\\D)' + COUNT + '(\\D|$)').test(named)) problems.push('comment count ' + COUNT + ' is not readable from the metadata');
      let truncated = false;
      let labelled = true;
      for (const el of [meta, ...meta.querySelectorAll('*')]) {
        if (el.getBoundingClientRect().width <= 1.5) continue;
        const cs = getComputedStyle(el);
        if ((cs.overflowX !== 'visible' || cs.textOverflow === 'ellipsis') && el.scrollWidth > el.clientWidth + 1) {
          truncated = true;
          const around = [el, ...el.querySelectorAll('*')];
          for (let n = el.parentElement; n; n = n.parentElement) { around.push(n); if (n === meta) break; }
          if (!around.some((e) => (e.title || '').includes(AUTHOR) || (e.getAttribute('aria-label') || '').includes(AUTHOR))) labelled = false;
        }
      }
      if (truncated && !labelled) problems.push('metadata is cut with no title or aria-label holding the full author name');
      return { problems, intersects, truncated, labelled, meta: box(m), button: box(b), card: box(c), text: norm(meta.textContent), title: labels(meta) };
    };
    let result = measure();
    for (let i = 0; i < 60 && result.problems.length > 0; i++) {
      await new Promise((resolve) => setTimeout(resolve, 50));
      result = measure();
    }
    return result;
  """

  @menu ~S"""
    const state = () => {
      const menu = document.querySelector(MENU);
      const btn = document.querySelector(BTN);
      const r = menu && menu.getBoundingClientRect();
      return !!menu && getComputedStyle(menu).display !== 'none' && r.width > 0 && r.height > 0 && btn.getAttribute('aria-expanded') === 'true';
    };
    for (let i = 0; i < 60 && !state(); i++) await new Promise((resolve) => setTimeout(resolve, 50));
    return state();
  """

  @tag :card_footer
  test "card footer keeps its metadata and options button apart", %{conn: conn} do
    author_name = System.fetch_env!("FOOTER_AUTHOR")
    count = String.to_integer(System.fetch_env!("FOOTER_COMMENTS"))

    viewports =
      "FOOTER_VIEWPORTS"
      |> System.fetch_env!()
      |> String.split(",", trim: true)
      |> Enum.map(fn pair -> pair |> String.split("x") |> Enum.map(&String.to_integer/1) end)

    author = user_fixture(%{github_username: author_name})
    commenter = user_fixture()
    drop = drop_fixture(%Drop{}, author, %{title: "Card footer layout drop"})

    for index <- 1..count do
      comment_fixture(drop, commenter, nil, %{body: "Footer comment #{index}"})
    end

    button = "#drop-card-menu-btn-#{drop.id}"
    menu = "#drop-card-menu-#{drop.id}"
    preamble = "const BTN = #{Jason.encode!(button)}, MENU = #{Jason.encode!(menu)}, AUTHOR = #{Jason.encode!(author_name)}, COUNT = #{count};\n"

    session = visit(conn, "/")

    unwrap(session, fn %{frame_id: frame} ->
      rows =
        for [width, height] <- viewports do
          resize_window(session, width, height)
          visit(session, "/")
          wait_for_element(session, button)

          measured = Frame.evaluate(frame, script(preamble, @measure), timeout: 10_000)

          clicked =
            case Frame.click(frame, button, %{timeout: 5_000}) do
              {:ok, _result} -> true
              _failure -> false
            end

          opened = clicked and Frame.evaluate(frame, script(preamble, @menu), timeout: 10_000) == true

          problems =
            measured["problems"] ++
              if(opened, do: [], else: ["options button did not open its menu"])

          Map.merge(measured, %{
            "width" => width,
            "height" => height,
            "opened" => opened,
            "problems" => problems
          })
        end

      IO.puts("FOOTER_EVIDENCE " <> Jason.encode!(rows))
      failures = Enum.reject(rows, &(&1["problems"] == []))
      assert failures == [], "Drop card footer problems: #{Jason.encode!(failures)}"
    end)
  end

  defp script(preamble, body), do: "(async () => {\n" <> preamble <> body <> "\n})()"
end
