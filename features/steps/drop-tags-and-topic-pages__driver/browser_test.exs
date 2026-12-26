defmodule DropTagsAndTopicPages.BrowserTest do
  use ElixirDropsWeb.FeatureCase, async: false

  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Repo
  alias ElixirDropsWeb.CoreComponents
  alias PhoenixTest.Playwright.Frame

  @moduletag :feature
  @moduletag timeout: 100_000

  # The editor's wording and markup are free, so its parts are found at run time.
  @lib ~S"""
  const TAGS = ['oban', 'ecto', 'genserver', 'phoenix-liveview', 'telemetry', 'a1', 'b2', 'c3', 'd4', 'e5', 'f6', 'c++'];
  const norm = (s) => (s || '').trim().toLowerCase().replace(/[\s_]+/g, '-');
  const live = () => !!document.querySelector('[data-phx-main].phx-connected');
  const visible = (s) => { const el = document.querySelector(s); return !!el && el.checkVisibility(); };
  const form = () => document.querySelector('#drops-editor-form');
  const about = (el) => [...(el.labels || [])].map((l) => l.textContent)
    .concat((el.getAttribute('aria-labelledby') || '').split(' ').map((id) => { const n = id && document.getElementById(id); return n ? n.textContent : ''; }))
    .concat(el.getAttribute('aria-label'), el.getAttribute('placeholder'), el.name, el.id).join(' ');
  const tagsInput = () => form() && [...form().querySelectorAll('input:not([type="hidden"]), textarea')].find((el) => el.checkVisibility() && /tag|topic/i.test(about(el)));
  const nameOf = (el) => norm([el.textContent, el.getAttribute('aria-label'), el.getAttribute('title')].filter(Boolean).join(' '));
  const removes = (el) => { const n = nameOf(el); return n === '' || n === 'x' || /remove|delete|clear|×|✕|✖|⨯/.test(n); };
  const removeControl = (tag) => {
    if (!form()) return null;
    const others = TAGS.filter((t) => t !== tag);
    const controls = [...form().querySelectorAll('button, [role="button"], a[href], input[type="button"], input[type="checkbox"]')].filter((c) => c.checkVisibility() && removes(c));
    const named = controls.find((c) => nameOf(c).includes(tag));
    if (named) return named;
    return controls.find((c) => {
      if (others.some((o) => nameOf(c).includes(o))) return false;
      for (let n = c.parentElement; n && n !== form(); n = n.parentElement) {
        const text = norm(n.textContent);
        if (text.includes(tag)) return others.every((o) => !text.includes(o));
        if (others.some((o) => text.includes(o))) return false;
      }
      return false;
    }) || null;
  };
  const offered = (tag) => [...document.querySelectorAll('option')].some((o) => norm(o.value) === tag) ||
    [...document.querySelectorAll('[role="option"], button, li, span, a, label')].some((el) => el.checkVisibility() && norm(el.textContent).includes(tag));
  const tagLinks = () => [...document.querySelectorAll('a[href^="/tags/"]')];
  const hrefs = () => JSON.stringify(tagLinks().map((a) => a.getAttribute('href')).sort());
  """

  @body "Plain words without code."

  test "an author tags a new Drop and a reader follows a chip to the topic page", %{conn: conn} do
    me = user_fixture(%{github_username: "tagauthor"})
    other = user_fixture(%{github_username: "otherauthor"})
    drop_fixture(%Drop{}, other, %{title: "Seeded published", tags: ["oban", "ecto"]})

    drop_fixture(%Drop{}, other, %{
      title: "Seeded pending",
      tags: ["secret-topic"],
      screenshot: %{status: :pending}
    })

    session = conn |> sign_in_user(me) |> visit("/") |> open_editor()

    session
    |> while_typing("oba", "the published tag oban is suggested", "offered('oban')")
    |> while_typing("ect", "the published tag ecto is suggested", "offered('ecto')")
    |> while_typing("sec", "unpublished tags are not suggested", "!offered('secret-topic')")
    |> fill_in("Title", with: "Journey tagged drop")
    |> fill_in("Body", with: @body)
    |> add_tag("oban", "oban", :enter)
    |> add_tag("genserver", "genserver", :comma)
    |> add_tag("ecto", "ecto", :enter)
    |> await("adding a tag does not save", "location.pathname === '/drops/new'")
    |> remove_tag("ecto")
    |> add_tag("Phoenix LiveView", "phoenix-liveview", :enter)
    |> click_button("Create Drop")
    |> await("the new Drop page", "location.pathname.startsWith('/d/') && tagLinks().length === 3")
    |> then(fn session ->
      drop = Repo.get_by!(Drop, title: "Journey tagged drop")
      assert Map.get(drop, :tags) == ["oban", "genserver", "phoenix-liveview"]
      path = "/d/#{drop.short_id}/#{drop.slug}"

      session
      |> await(
        "one chip per tag",
        ~s|hrefs() === JSON.stringify(['/tags/genserver', '/tags/oban', '/tags/phoenix-liveview'])|
      )
      |> await(
        "chips are named, focusable, normal links",
        "tagLinks().every((a) => a.textContent.includes(a.getAttribute('href').slice(6)) && a.tabIndex >= 0 && !/nofollow|sponsored|ugc/.test(a.rel))"
      )
      |> activate(~s(a[href="/tags/phoenix-liveview"]))
      |> await(
        "the topic page lists the Drop",
        "location.pathname === '/tags/phoenix-liveview' && visible('a[href=\"#{path}\"]') && document.body.innerText.includes('Journey tagged drop')"
      )
      |> activate(~s(a[href="#{path}"]))
      |> await(
        "back on the Drop",
        "location.pathname === '#{path}' && document.querySelector('h1').textContent.trim() === 'Journey tagged drop'"
      )
    end)
  end

  test "an author changes and then removes all tags of a Drop", %{conn: conn} do
    me = user_fixture(%{github_username: "tageditor"})

    drop =
      drop_fixture(%Drop{}, me, %{title: "Editable drop", body: @body, tags: ["oban", "ecto"]})

    path = "/d/#{drop.short_id}/#{drop.slug}"

    conn
    |> sign_in_user(me)
    |> visit("/")
    |> await("the Drop card", "live() && visible('a[href=\"#{path}\"]')")
    |> activate(~s(a[href="#{path}"]))
    |> open_edit(drop)
    |> await("stored tags can be removed", "removeControl('oban') && removeControl('ecto')")
    |> remove_tag("oban")
    |> add_tag("telemetry", "telemetry", :enter)
    |> click_button("Update Drop")
    |> await(
      "the changed chips",
      ~s|location.pathname === '#{path}' && hrefs() === JSON.stringify(['/tags/ecto', '/tags/telemetry'])|
    )
    |> open_edit(drop)
    |> remove_tag("ecto")
    |> remove_tag("telemetry")
    |> click_button("Update Drop")
    |> await(
      "no chips without tags",
      "location.pathname === '#{path}' && !!document.querySelector('#drop-body') && tagLinks().length === 0"
    )

    assert Map.get(Repo.get!(Drop, drop.id), :tags) == []
  end

  test "the editor refuses an invalid tag and a sixth tag", %{conn: conn} do
    me = user_fixture(%{github_username: "tagrefused"})
    title = "Refused tags drop"

    session =
      conn
      |> sign_in_user(me)
      |> visit("/")
      |> open_editor()
      |> fill_in("Title", with: title)
      |> fill_in("Body", with: @body)
      |> enter_tag("c++", :enter)
      |> pause()
      |> click_button("Create Drop")
      |> pause()
      |> await_error(["c++"])

    refute Repo.get_by(Drop, title: title)

    five = ["a1", "b2", "c3", "d4", "e5"]

    session =
      session
      |> visit("/")
      |> open_editor()
      |> fill_in("Title", with: title)
      |> fill_in("Body", with: @body)

    five
    |> Enum.reduce(session, &add_tag(&2, &1, &1, :enter))
    |> enter_tag("f6", :enter)
    |> pause()
    |> click_button("Create Drop")
    |> pause()
    |> await_error(five ++ ["f6"])

    refute Repo.get_by(Drop, title: title)
  end

  defp await_error(session, tags) do
    attrs = %{"title" => "t", "body" => "b", "short_id" => "s", "tags" => tags}
    changeset = Drop.changeset(%Drop{}, attrs)
    assert {message, opts} = changeset.errors[:tags]
    shown = Jason.encode!(CoreComponents.translate_error({message, opts}))

    await(
      session,
      "the tag error is shown",
      "location.pathname === '/drops/new' && document.body.innerText.includes(#{shown})"
    )
  end

  defp open_editor(session) do
    session
    |> await("the create button", "live() && visible('#create-drop-button')")
    |> activate("#create-drop-button")
    |> await("the editor with a tags field", "location.pathname === '/drops/new' && live() && tagsInput()")
  end

  defp open_edit(session, drop) do
    menu = "#action-row-menu-btn-#{drop.id}"
    edit = "#edit-drop-page-#{drop.id}"

    session
    |> await("the Drop page", "location.pathname === '/d/#{drop.short_id}/#{drop.slug}' && live() && visible('#{menu}')")
    |> activate(menu)
    |> await("the Edit Drop link", "visible('#{edit}')")
    |> activate(edit)
    |> await("the edit form", "location.pathname.endsWith('/edit') && live() && tagsInput()")
  end

  # Types a tag and separates it, then waits until it can be removed again.
  defp add_tag(session, text, tag, key) do
    session
    |> enter_tag(text, key)
    |> await("a remove control for #{tag}", "removeControl('#{tag}')")
  end

  defp enter_tag(session, text, :comma), do: type_tags(session, text <> ",")

  defp enter_tag(session, text, :enter) do
    session
    |> type_tags(text)
    |> unwrap(&Frame.press(&1.frame_id, tags_selector(&1.frame_id), "Enter"))
  end

  defp remove_tag(session, tag) do
    session
    |> await("a remove control for #{tag}", "removeControl('#{tag}')")
    |> unwrap(fn %{frame_id: frame_id} ->
      script = "(() => { #{@lib} removeControl('#{tag}').click(); return true; })()"
      assert Frame.evaluate(frame_id, script) == true
    end)
    |> await("#{tag} is removed", "!removeControl('#{tag}')")
  end

  # Suggestions may follow the typed text; the text is erased again afterwards.
  defp while_typing(session, prefix, label, expression) do
    session = session |> type_tags(prefix) |> pause() |> await(label, expression)

    Enum.reduce(1..String.length(prefix), session, fn _index, session ->
      unwrap(session, &Frame.press(&1.frame_id, tags_selector(&1.frame_id), "Backspace"))
    end)
  end

  defp type_tags(session, text) do
    session
    |> await("the tags field", "tagsInput()")
    |> unwrap(&Frame.type(&1.frame_id, tags_selector(&1.frame_id), text))
  end

  # An id or name survives LiveView re-renders; an added attribute would not.
  defp tags_selector(frame_id) do
    script = """
    (() => { #{@lib}
      const el = tagsInput();
      if (!el) return '';
      if (el.id) return '[id="' + el.id + '"]';
      if (el.name) return '#drops-editor-form [name="' + el.name + '"]';
      el.setAttribute('data-acceptance-tags', '');
      return '[data-acceptance-tags]';
    })()
    """

    selector = Frame.evaluate(frame_id, script)
    assert is_binary(selector) and selector != "", "the tags field is gone"
    selector
  end

  defp pause(session) do
    Process.sleep(700)
    session
  end

  # Keyboard activation: the control itself takes focus before Enter is pressed.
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
