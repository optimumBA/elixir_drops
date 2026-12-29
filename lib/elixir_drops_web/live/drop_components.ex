defmodule ElixirDropsWeb.DropComponents do
  @moduledoc false

  use ElixirDropsWeb, :html

  alias ElixirDrops.Accounts.User
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.MarkdownPlainText
  alias ElixirDropsWeb.Icons

  @hidden_class "hidden"
  @popup_class "show-pop-up"

  @type assigns :: map()
  @type html :: binary()
  @type javascript :: Phoenix.LiveView.JS.t()
  @type rendered :: Phoenix.LiveView.Rendered.t()
  @type selector :: String.t()

  attr :current_url, :string
  attr :current_user, User
  attr :live?, :boolean, default: true
  attr :live_action, :atom, required: true
  attr :notification_count, :integer, default: 0
  attr :search_query, :string, default: ""
  attr :search_suggestions, :list, default: []
  attr :show_suggestions?, :boolean, default: false

  @spec navbar(assigns()) :: rendered()
  def navbar(assigns) do
    ~H"""
    <header class="header py-2 w-full relative z-30">
      <div class="site-column">
        <nav class="flex items-center justify-between gap-x-2 nav-primary">
          <div class="shrink-0">
            <.link href={~p"/"} aria-label="ElixirDrops home">
              <Icons.elixir_drops_logo class="w-28 sm:w-32 md:w-48" />
            </.link>
          </div>
          <!-- Desktop Search -->
          <div class="hidden lg:flex flex-1 max-w-md mx-8">
            <.search_input_desktop
              current_user={@current_user}
              live?={@live?}
              search_query={@search_query}
              search_suggestions={@search_suggestions}
              show_suggestions?={@show_suggestions?}
            />
          </div>
          <div>
            <div class="flex items-center gap-x-2 sm:gap-x-4">
              <!-- Mobile/Tablet Search Icon -->
              <button
                type="button"
                id="search-trigger"
                class="lg:hidden p-2 text-[#4F4F4F] hover:text-[#5947F1]"
                aria-label="Search Drops"
                aria-expanded="false"
                aria-controls="search-overlay"
                phx-click={
                  JS.toggle(to: "#search-overlay")
                  |> JS.toggle_attribute({"aria-expanded", "true", "false"}, to: "#search-trigger")
                }
              >
                <.icon name="hero-magnifying-glass" class="h-5 w-5" />
              </button>
              <!-- Create Drop Button - Always visible -->
              <.create_drop_button current_user={@current_user} live_action={@live_action} />
              <.view_notifications_component
                current_user={@current_user}
                notification_count={@notification_count}
              />

              <%= if @current_user do %>
                <div
                  class="flex items-center gap-x-3"
                  phx-click-away={
                    JS.add_class("hidden", to: "#slide-menu")
                    |> JS.set_attribute({"aria-expanded", "false"}, to: "#account-menu-trigger")
                  }
                >
                  <button
                    type="button"
                    id="account-menu-trigger"
                    class="flex items-center gap-x-3 cursor-pointer"
                    aria-label={"Account menu for #{@current_user.github_username}"}
                    aria-expanded="false"
                    aria-controls="slide-menu"
                    phx-click={
                      JS.toggle_class("hidden", to: "#slide-menu")
                      |> JS.toggle_attribute({"aria-expanded", "true", "false"},
                        to: "#account-menu-trigger"
                      )
                    }
                  >
                    <img src={@current_user.avatar} alt="" class="w-10 h-10 rounded-full" />
                    <span class="hidden md:block">{@current_user.github_username}</span>
                    <.icon name="hero-chevron-down" class="hidden md:block text-[#4F4F4F]" />
                  </button>
                  <.slide_menu current_user={@current_user} />
                </div>
              <% else %>
                <.link
                  href={~p"/auth/github?return_to=#{@current_url}"}
                  rel="nofollow"
                  class="font-semibold text-[#eae8fd] text-xs md:text-sm bg-blue_primary hover:opacity-80 px-2 md:px-5 py-2 rounded-lg flex items-center gap-x-2 whitespace-nowrap shrink-0"
                >
                  <span class="shrink-0"><Icons.github_icon /></span>
                  <span>Sign in<span class="hidden sm:inline"> with GitHub</span></span>
                </.link>
              <% end %>
            </div>
          </div>
        </nav>
      </div>
    </header>
    """
  end

  @spec dnsimple_sponsor_card(assigns()) :: rendered()
  def dnsimple_sponsor_card(assigns) do
    ~H"""
    <a
      id="dnsimple-homepage-feed"
      href="https://blog.dnsimple.com/2026/10/making-dns-erlang-fast/?utm_source=elixirdrops&utm_medium=native&utm_campaign=dnsimple_q4_2026&utm_content=homepage-feed"
      target="_blank"
      rel="sponsored noopener"
      aria-label="Sponsored by DNSimple: Making dns_erlang Fast: Binary Tricks for the BEAM"
      class="block no-underline focus:outline-none focus:ring-2 focus:ring-[#5947F1] focus:ring-offset-2 rounded-2xl"
    >
      <div class="drop-card">
        <div class="drop-content">
          <div class="mb-3 flex items-center gap-3">
            <img
              src={~p"/images/dnsimple-logomark-classic.svg"}
              alt="DNSimple"
              class="h-10 w-10 shrink-0 object-contain"
            />
            <span class="rounded border border-[#d1d5db] bg-[#f3f4f6] px-1.5 py-0.5 text-[10px] font-medium leading-4 text-[#4b5563]">
              Sponsored
            </span>
          </div>
          <h2 class="drop-title">Making dns_erlang Fast: Binary Tricks for the BEAM</h2>
          <div class="drop-body">
            Binary parsing and encoding patterns from DNSimple’s Erlang DNS library.
          </div>
          <p class="mb-4 text-sm font-medium text-[#5947F1]">
            Read the article <span aria-hidden="true">→</span>
          </p>
          <div class="drop-meta">
            <img
              src={~p"/images/dnsimple-logomark-classic.svg"}
              alt=""
              class="user-avatar"
            />
            <p class="text-xs text-[#6b6b6b]">DNSimple · Sponsor</p>
          </div>
        </div>
      </div>
    </a>
    """
  end

  attr :class, :string, default: nil
  attr :decorative, :boolean, default: false
  attr :user, :any, default: nil
  slot :inner_block, required: true

  @doc """
  Links a contributor's avatar or name to that contributor's public profile.

  A missing or unresolvable user (no short_id) renders a plain, unlinked wrapper so no
  empty or placeholder link is emitted. A `decorative` link repeats a sibling link
  to the same profile and is hidden from keyboard and assistive technology.
  """
  @spec contributor_link(assigns()) :: rendered()
  def contributor_link(assigns) do
    assigns = assign(assigns, :profile_id, profile_id(assigns.user))

    ~H"""
    <a
      :if={@profile_id}
      href={~p"/u/#{@profile_id}"}
      class={["hover:text-[#5947F1]", @class]}
      tabindex={@decorative && "-1"}
      aria-hidden={@decorative && "true"}
    >
      {render_slot(@inner_block)}
    </a>
    <span :if={!@profile_id} class={@class}>{render_slot(@inner_block)}</span>
    """
  end

  defp profile_id(%{short_id: short_id}) when is_binary(short_id) and short_id != "",
    do: short_id

  defp profile_id(_user), do: nil

  attr :drop, Drop, required: true
  attr :open_menus, :map, default: %{}
  attr :show_card_menu?, :boolean, default: false
  attr :user_id, :string

  @spec drop_card(assigns()) :: rendered()
  def drop_card(assigns) do
    assigns = assign(assigns, :text, get_preview_text(assigns.drop.body))

    ~H"""
    <div class="drop-card">
      <div :if={@drop.screenshot} class="screenshot-wrapper">
        <div :if={@drop.screenshot.internal_url} class="screenshot-header">
          <div class="window-dot"></div>
          <div class="window-dot"></div>
          <div class="window-dot"></div>
        </div>
        <img
          :if={@drop.screenshot && @drop.screenshot.internal_url}
          src={@drop.screenshot.internal_url}
          alt={"Screenshot preview of #{plain_title(@drop.title)}"}
          class="screenshot-image"
          id={"drop-image:#{@drop.id}"}
        />
      </div>

      <div class="drop-content">
        <h2 class="drop-title">
          <.link
            navigate={~p"/d/#{@drop.short_id}/#{@drop.slug}"}
            class="after:absolute after:inset-0 after:content-['']"
          >
            {render_title(@drop.title)}
          </.link>
        </h2>
        <div class="drop-body">
          {@text}
        </div>

        <div class="flex items-center justify-between gap-2">
          <div class="drop-meta min-w-0 flex-1 flex-nowrap overflow-hidden">
            <.contributor_link
              user={@drop.user}
              class="relative z-10 flex min-w-0 shrink items-center gap-2"
            >
              <img
                :if={@drop.user && @drop.user.avatar}
                src={@drop.user.avatar}
                alt=""
                class="user-avatar shrink-0"
              />
              <span :if={@drop.user} class="truncate" title={@drop.user.github_username}>
                {@drop.user.github_username}
              </span>
            </.contributor_link>
            <p class="text-[#6b6b6b] text-xs whitespace-nowrap shrink-0 before:content-['•'] before:mr-1">
              <.created_at drop={@drop} />
            </p>

            <div
              :if={@drop.comment_count > 0}
              class="flex items-center gap-1 text-[#6b6b6b] text-xs whitespace-nowrap shrink-0 before:content-['•'] before:mr-1"
            >
              <div class="w-4 h-4 shrink-0">
                <.icon name="hero-chat-bubble-oval-left-ellipsis" class="w-full h-full object-cover" />
              </div>
              <div><span class="sr-only">Comment count: </span>{@drop.comment_count}</div>
            </div>
          </div>

          <%= if @show_card_menu? do %>
            <div class="card-menu-anchor relative z-10 shrink-0">
              <button
                class="text-[#6b6b6b] hover:text-[#5947F1] cursor-pointer p-2"
                id={"drop-card-menu-btn-#{@drop.id}"}
                aria-label={"Drop options for #{plain_title(@drop.title)}"}
                aria-expanded="false"
                aria-controls={"drop-card-menu-#{@drop.id}"}
                phx-click={
                  JS.toggle(to: "#drop-card-menu-#{@drop.id}")
                  |> JS.toggle_attribute({"aria-expanded", "true", "false"},
                    to: "#drop-card-menu-btn-#{@drop.id}"
                  )
                }
                phx-stop-propagation="true"
                type="button"
              >
                <Icons.three_dots_icon class="h-5 w-5 pointer-events-none" />
              </button>
              <.drop_card_menu
                author?={@drop.user_id == @user_id}
                bookmarked={@drop.bookmarked}
                id={@drop.id}
                short_id={@drop.short_id}
                slug={@drop.slug}
                signed_in?={@user_id != nil}
              />
            </div>
          <% else %>
            <.drop_card_action_default
              id={"#{@drop.id}-main"}
              short_id={@drop.short_id}
              slug={@drop.slug}
            />
          <% end %>
        </div>
      </div>
    </div>
    """
  end

  defp created_at(assigns) do
    ~H"""
    <relative-time datetime={"#{assigns.drop.inserted_at}Z"}>
      {Timex.format!(assigns.drop.inserted_at, "{relative}", :relative)}
    </relative-time>
    """
  end

  attr :bookmark_count, :integer, default: 0
  attr :comment_count, :integer
  attr :current_user, User, default: nil
  attr :drop, Drop, required: true
  attr :sidebar_sponsors, :list, required: true

  slot :extras

  @spec drop(assigns()) :: rendered()
  def drop(assigns) do
    ~H"""
    <div
      id={"sponsor-impressions-#{@drop.short_id}"}
      class="site-column text-sm md:text-base leading-[1.5] relative lg:grid lg:grid-cols-[minmax(0,1fr)_300px] lg:gap-8 lg:items-start"
      data-drop-id={@drop.short_id}
      phx-hook="SponsorImpression"
      phx-mounted={JS.add_class("shadow-md shadow-[#c4c0c8]", to: ".header")}
    >
      <div class="w-full min-w-0">
        <div class="flex justify-between items-start">
          <h1 class="font-[500] text-2xl md:text-4xl flex-1">{render_title(@drop.title)}</h1>
        </div>

        <div class="flex gap-x-3 items-center border-b border-gray-200 py-5">
          <.contributor_link user={@drop.user} decorative>
            <img
              :if={@drop.user && @drop.user.avatar}
              src={@drop.user.avatar}
              alt={@drop.user.github_username}
              class="rounded-full h-12 w-12 object-cover"
            />
          </.contributor_link>
          <div>
            <p class="mb-1">
              <.contributor_link user={@drop.user}>
                {@drop.user && @drop.user.github_username}
              </.contributor_link>
            </p>
            <p class="text-[#696969] text-xs">
              <.created_at drop={@drop} />
            </p>
          </div>
        </div>

        <ul :if={@drop.tags != []} class="flex flex-wrap gap-2 pt-4" aria-label="Topics">
          <li :for={tag <- @drop.tags}>
            <.link
              href={~p"/tags/#{tag}"}
              class="inline-block rounded-full bg-[#eae8fd] px-3 py-1 text-xs font-medium text-[#4F42D2] hover:underline focus:outline-none focus-visible:ring-2 focus-visible:ring-[#5947F1] focus-visible:ring-offset-2"
            >
              {tag}
            </.link>
          </li>
        </ul>
        <!-- Action row below author's name -->
        <div class="flex items-center justify-between py-4 border-b border-gray-200">
          <div class="flex items-center gap-4 text-[#6b6b6b]">
            <div :if={@comment_count > 0} class="flex items-center gap-2">
              <.icon name="hero-chat-bubble-oval-left-ellipsis" class="w-5 h-5" />
              <span class="inline text-sm">
                {@comment_count} {if @comment_count == 1, do: "comment", else: "comments"}
              </span>
            </div>
            <div :if={@bookmark_count > 0} id="drop-bookmark-count" class="flex items-center gap-2">
              <.icon name="hero-bookmark" class="w-5 h-5" />
              <span class="inline text-sm">
                {@bookmark_count} {if @bookmark_count == 1, do: "bookmark", else: "bookmarks"}
              </span>
            </div>
          </div>
          <!-- Right side: Action buttons -->
          <div class="flex items-center gap-4">
            <!-- Copy link button -->
            <button
              type="button"
              class="flex items-center gap-2 text-[#6b6b6b] hover:text-[#5947F1] cursor-pointer"
              id={"single-drop-copy-link-#{@drop.id}"}
              aria-label="Copy link"
              data-clipboard-text={url(~p"/d/#{@drop.short_id}/#{@drop.slug}")}
              phx-hook="CopyToClipboard"
            >
              <.icon name="hero-link" class="h-5 w-5" />
              <span class="hidden md:inline text-sm">Copy link</span>
            </button>
            <.bookmark_button
              bookmarked={@drop.bookmarked}
              drop_id={@drop.id}
              id={"single-drop-bookmark-#{@drop.id}"}
              signed_in?={@current_user != nil}
              variant={:page}
            />
            <!-- Three dots menu button and its menu, anchored to the trigger -->
            <div class="relative">
              <button
                class="text-[#6b6b6b] hover:text-[#5947F1] cursor-pointer p-2"
                id={"action-row-menu-btn-#{@drop.id}"}
                aria-label="Drop options"
                aria-expanded="false"
                aria-controls={"drop-menu-#{@drop.id}"}
                phx-click={
                  JS.toggle(to: "#drop-menu-#{@drop.id}")
                  |> JS.toggle_class("opacity-0", to: "#drop-menu-#{@drop.id}")
                  |> JS.toggle_attribute({"aria-expanded", "true", "false"},
                    to: "#action-row-menu-btn-#{@drop.id}"
                  )
                }
                type="button"
              >
                <Icons.three_dots_icon class="h-5 w-5" />
              </button>
              <!-- Three-dots dropdown menu -->
              <.drop_page_menu
                id={@drop.id}
                author?={@current_user && @current_user.id == @drop.user_id}
                short_id={@drop.short_id}
              />
            </div>
          </div>
        </div>

        <a
          id="appsignal-drop-banner"
          href={~p"/go/appsignal/drop-banner"}
          target="_blank"
          rel="sponsored noopener"
          aria-label="Sponsored by AppSignal: Slow Ecto Query? See The Exact Line. Start Free, No Card"
          class="my-6 block rounded-2xl bg-[#18221c] px-5 py-4 text-white shadow-sm transition hover:bg-[#202d25] focus:outline-none focus:ring-2 focus:ring-[#5947F1] focus:ring-offset-2 sm:px-6"
        >
          <span class="mb-3 block text-[11px] font-medium uppercase tracking-[0.16em] text-[#cbd8bf]">
            Sponsored
          </span>
          <span class="flex items-center gap-5">
            <img
              src={~p"/images/appsignal.svg"}
              alt="AppSignal"
              class="h-14 w-14 shrink-0 object-contain"
            />
            <span class="min-w-0 flex-1">
              <span class="block text-sm font-medium text-[#ebf1d9]">AppSignal</span>
              <span class="mt-1 block text-lg font-medium leading-snug">
                Slow Ecto Query? See The Exact Line.
              </span>
              <span class="mt-1 block text-sm leading-5 text-[#dce6d3]">
                Trace Ecto queries to the line of code. Errors, traces, logs, BEAM metrics in one tool.
              </span>
            </span>
            <span class="hidden shrink-0 rounded-lg bg-[#ebf1d9] px-4 py-2 text-sm font-medium text-[#18221c] sm:block">
              Start Free, No Card
            </span>
          </span>
          <span class="mt-4 block rounded-lg bg-[#ebf1d9] px-4 py-2 text-center text-sm font-medium text-[#18221c] sm:hidden">
            Start Free, No Card
          </span>
        </a>

        <div
          class="leading-[1.6] grid w-full py-3 drop-full-content"
          id="drop-body"
          phx-hook="DropBodyContainer"
        >
          {to_html(@drop.body)}
        </div>

        <.copy_prompt />

        {render_slot(@extras)}
      </div>

      <aside id="drop-sponsor-sidebar" class="hidden space-y-4 lg:block" aria-label="Sponsored">
        <.sidebar_ad :for={sponsor <- @sidebar_sponsors} sponsor={sponsor} />
      </aside>
    </div>
    """
  end

  attr :sponsor, :atom, required: true

  defp sidebar_ad(%{sponsor: :vca} = assigns) do
    ~H"""
    <a
      id="vca-drop-sidebar"
      href="https://vibecodingforadults.com/?utm_source=elixirdrops&amp;utm_medium=referral&amp;utm_campaign=vca_course&amp;utm_content=sidebar"
      target="_blank"
      rel="sponsored noopener"
      class="flex h-[250px] w-[300px] flex-col rounded-2xl bg-[#101116] p-4 text-[#fff9f2] focus:outline-none focus:ring-2 focus:ring-[#5947F1] focus:ring-offset-2"
      style="font-family: Arial, sans-serif"
    >
      <span class="text-[10px] uppercase tracking-[0.12em] text-[#d2c9c0]">Sponsored</span>
      <span class="mt-2 flex items-center gap-2.5">
        <img src={~p"/images/vca-mark.svg"} alt="" class="h-[38px] w-[42px] object-contain" />
        <span class="text-base font-bold leading-[1.08]">Vibe Coding<br />for Adults</span>
      </span>
      <span class="mt-3 text-lg font-bold leading-[1.15]">Build, test, and ship apps with coding agents.</span>
      <span class="mt-[7px] text-xs leading-[1.4] text-[#f2eae1]">Learn how to turn an idea into working software, catch mistakes, and make changes without breaking what already works.</span>
      <span class="mt-auto rounded-lg bg-[#ff6b00] p-[9px] text-center text-[13px] font-bold text-[#101116]">Explore the course →</span>
    </a>
    """
  end

  defp sidebar_ad(%{sponsor: :dnsimple} = assigns) do
    ~H"""
    <a
      id="dnsimple-drop-sidebar"
      href="https://blog.dnsimple.com/2026/11/a-late-answer-is-a-wrong-answer/?utm_source=elixirdrops&utm_medium=native&utm_campaign=dnsimple_sidebar_2026_12&utm_content=drop-sidebar"
      target="_blank"
      rel="sponsored noopener"
      aria-label="Sponsored by DNSimple: A Late Answer Is a Wrong Answer"
      class="flex h-[250px] w-[300px] flex-col rounded-2xl border border-[#e8e8e8] bg-white p-4 text-[#242424] shadow-sm transition hover:border-[#5947F1] focus:outline-none focus:ring-2 focus:ring-[#5947F1] focus:ring-offset-2"
    >
      <span class="text-[11px] font-medium uppercase tracking-[0.16em] text-[#626875]">
        Sponsored
      </span>
      <span class="mt-2 flex items-center gap-3">
        <img
          src={~p"/images/dnsimple-logomark-classic.svg"}
          alt=""
          class="h-10 w-10 shrink-0 object-contain"
        />
        <span class="text-lg font-medium">DNSimple</span>
      </span>
      <span class="mt-2 block text-base font-medium leading-tight">
        A Late Answer Is a Wrong Answer
      </span>
      <span class="mt-1 block text-xs leading-4 text-[#626875]">
        How DNSimple uses heaps, continuations, and ETS to answer DNS queries faster on the BEAM.
      </span>
      <span class="mt-auto block rounded-lg bg-[#f1efff] px-4 py-2 text-center text-sm font-medium text-[#4330bd]">
        Read the article
      </span>
    </a>
    """
  end

  defp sidebar_ad(%{sponsor: :appsignal} = assigns) do
    ~H"""
    <a
      id="appsignal-drop-sidebar"
      href={~p"/go/appsignal/drop-sidebar"}
      target="_blank"
      rel="sponsored noopener"
      aria-label="Sponsored by AppSignal: Phoenix Monitoring With BEAM Metrics No One Else Has. Try AppSignal Free"
      class="flex h-[250px] w-[300px] flex-col rounded-2xl bg-[#18221c] p-4 text-white shadow-sm transition hover:bg-[#202d25] focus:outline-none focus:ring-2 focus:ring-[#5947F1] focus:ring-offset-2"
    >
      <span class="text-[11px] font-medium uppercase tracking-[0.16em] text-[#cbd8bf]">
        Sponsored
      </span>
      <span class="mt-2 flex items-center gap-3">
        <img
          src={~p"/images/appsignal.svg"}
          alt="AppSignal"
          class="h-10 w-10 shrink-0 object-contain"
        />
        <span class="text-lg font-medium">AppSignal</span>
      </span>
      <span class="mt-2 block text-base font-medium leading-tight">
        Phoenix Monitoring With BEAM Metrics No One Else Has
      </span>
      <span class="mt-1 block text-xs leading-4 text-[#dce6d3]">
        Monitor Phoenix and LiveView end to end. Errors, performance, hosts and logs in one tool.
      </span>
      <span class="mt-auto block rounded-lg bg-[#ebf1d9] px-4 py-2 text-center text-sm font-medium text-[#18221c]">
        Try AppSignal Free
      </span>
    </a>
    """
  end

  attr :condition, :boolean, required: true

  @spec welcome_message(assigns()) :: rendered()
  def welcome_message(assigns) do
    ~H"""
    <div
      :if={@condition}
      class="text-[#EAE8FD] text-sm bg-gradient-to-r from-[#4b37f0] via-[#5444f1] to-[#5f4ef2] py-4 pb-6 welcome-message"
      id="welcome-message"
      phx-hook="WelcomeMessage"
    >
      <div class="site-column">
        <div class="w-full flex justify-end items-center">
          <button
            type="button"
            class="ml-auto"
            aria-label="Dismiss welcome message"
            phx-click={hide_welcome_message()}
          >
            <.icon name="hero-x-mark-solid" class="h-8 w-8 border" />
          </button>
        </div>

        <h2 class="font-[500] text-[20px] tracking-wide mb-3">
          Welcome to ElixirDrops!
        </h2>

        <p class="text-[16px] tracking-wide leading-[24px]">
          ElixirDrops is a collection of short, practical Elixir, Phoenix and OTP tips. Sign in with GitHub to share your own Drops and join the discussion.
        </p>
      </div>
    </div>
    """
  end

  attr :active, :atom, values: [:drops, :bookmarks], default: :drops
  attr :current_user, User, required: true
  attr :profile_search_suggestions, :list, default: []
  attr :search_query, :string, default: ""
  attr :search_suggestions, :list, default: []
  attr :show_profile_suggestions?, :boolean, default: false
  attr :show_search?, :boolean, default: true

  @spec user_drops_header(assigns()) :: rendered()
  def user_drops_header(assigns) do
    ~H"""
    <div class="w-full" phx-mounted={JS.remove_class("shadow-md shadow-[#c4c0c8]", to: ".header")}>
      <div class="text-[#EAE8FD] text-xl bg-gradient-to-r from-[#4b37f0] via-[#5444f1] to-[#5f4ef2] py-6">
        <div class="site-column flex flex-col md:flex-row items-center gap-x-3">
          <div>
            <img src={@current_user.avatar} alt="" class="w-16 h-16 rounded-full object-fill" />
          </div>
          <p>
            {@current_user.github_username}
          </p>
        </div>
      </div>

      <nav class="bg-[#f6f6f6] shadow-md shadow-[#cfcdd2] nav-secondary">
        <div class="site-column flex items-center">
          <ul class="flex w-full items-center" id="secondary-nav-links">
            <li class={secondary_nav_class(@active == :drops)}>
              <.link href={~p"/profile"}>
                My drops
              </.link>
            </li>
            <li class={secondary_nav_class(@active == :bookmarks)}>
              <.link href={~p"/bookmarks"}>
                Bookmarks
              </.link>
            </li>
            <!-- User Profile Search Input -->
            <li
              :if={@show_search?}
              class="min-h-full min-w-0 flex-1 md:flex-none py-4 border-b-2 border-b-transparent hover:border-b-gray-300 flex items-center"
            >
              <div
                id="profile-search-input"
                class="relative w-full min-w-0 md:w-auto"
                phx-hook="SearchSuggestions"
              >
                <form
                  phx-submit={JS.push("search_submit") |> JS.hide(to: "#profile-search-dropdown")}
                  class="relative flex items-center"
                >
                  <.icon name="hero-magnifying-glass" class="absolute left-3 h-4 w-4 text-gray-500" />
                  <label for="profile-search-query" class="sr-only">Search Drops</label>
                  <input
                    id="profile-search-query"
                    type="text"
                    name="query"
                    value={@search_query}
                    placeholder="Search Drops"
                    phx-change="load_suggestions"
                    role="combobox"
                    aria-autocomplete="list"
                    aria-controls="profile-search-dropdown"
                    aria-expanded={
                      to_string(@show_profile_suggestions? and @profile_search_suggestions != [])
                    }
                    class={[
                      "pl-10 pr-4 py-2 bg-transparent border-0",
                      "focus:outline-none focus:ring-0 placeholder-gray-500 text-sm",
                      "min-w-0 w-full md:w-auto md:min-w-[200px]"
                    ]}
                  />
                </form>
                <!-- Search Suggestions Dropdown -->
                <div
                  :if={@show_profile_suggestions? and @profile_search_suggestions != []}
                  id="profile-search-dropdown"
                  class={[
                    "absolute top-full left-0 mt-1 bg-white rounded-lg shadow-lg border border-gray-200 z-50",
                    "max-h-80 overflow-y-auto min-w-[200px]"
                  ]}
                >
                  <div class="py-2" role="listbox" aria-label="Search suggestions">
                    <div
                      :for={{suggestion, index} <- Enum.with_index(@profile_search_suggestions)}
                      id={"profile-search-option-#{index}"}
                      class="px-4 py-2 hover:bg-gray-50 cursor-pointer group"
                      role="option"
                      aria-selected="false"
                      phx-click={
                        JS.push("search_submit", value: %{query: suggestion.query})
                        |> JS.hide(to: "#profile-search-dropdown")
                      }
                    >
                      <div class="flex items-center justify-between">
                        <div class="flex items-center gap-2">
                          <.icon
                            :if={suggestion.type == :history}
                            name="hero-clock"
                            class="h-4 w-4 text-gray-500"
                          />
                          <.icon
                            :if={suggestion.type == :popular}
                            name="hero-magnifying-glass"
                            class="h-4 w-4 text-gray-500"
                          />
                          <span class="text-sm text-gray-900">{suggestion.query}</span>
                        </div>
                        <button
                          :if={suggestion.type == :history}
                          type="button"
                          aria-label={"Delete search history entry: #{suggestion.query}"}
                          phx-click={
                            JS.push("delete_search_history", value: %{id: suggestion.id})
                            |> JS.show(to: "#profile-search-dropdown")
                          }
                          class="opacity-0 group-hover:opacity-100 group-focus-within:opacity-100 focus:opacity-100 p-1 text-gray-500 hover:text-gray-600"
                        >
                          <.icon name="hero-trash" class="h-3 w-3" />
                        </button>
                      </div>
                    </div>
                  </div>
                </div>
              </div>
            </li>
          </ul>
        </div>
      </nav>
    </div>
    """
  end

  defp secondary_nav_class(active?) do
    [
      "min-h-full py-4 border-b-2 flex items-center mr-4 md:mr-8",
      (active? && "border-b-[#887ce1]") || "border-b-transparent hover:border-b-gray-300"
    ]
  end

  @spec signin_popup_message(assigns()) :: rendered()
  def signin_popup_message(assigns) do
    ~H"""
    <div
      id="signin-popup-message"
      role="dialog"
      aria-modal="true"
      aria-labelledby="signin-popup-title"
      class={[
        "hidden bg-white absolute rounded-lg shadow-md shadow-[#b2b2b2] z-[10000] grid",
        "top-[50%] left-[50%] translate-x-[-50%] translate-y-[-50%]",
        "w-[95%] md:w-[40%] py-4 md:py-6 px-4"
      ]}
      phx-click-away={hide_popup("signin-popup-message")}
      phx-window-keydown={hide_popup("signin-popup-message")}
      phx-key="escape"
    >
      <.focus_wrap id="signin-popup-focus-wrap" class="grid">
        <button
          type="button"
          class="ml-auto"
          aria-label="Close sign-in dialog"
          phx-click={hide_popup("signin-popup-message")}
        >
          <.icon name="hero-x-mark-solid" class="h-5 w-5" />
        </button>
        <div class="mx-auto mb-4">
          <img src={~p"/images/logo.png"} alt="" />
        </div>
        <p id="signin-popup-title" class="text-sm md:text-base mx-auto mb-6">
          Take a moment to sign in to continue on ElixirDrops!
        </p>
        <.link
          href={~p"/auth/github"}
          rel="nofollow"
          class="font-semibold text-[#eae8fd] text-sm md:text-base bg-blue_primary hover:opacity-80 w-[55%] md:w-[45%] py-2 md:py-2 mx-auto rounded-lg flex justify-center items-center gap-x-2"
        >
          <span><Icons.github_icon /></span>
          <span> Sign in with GitHub</span>
        </.link>
      </.focus_wrap>
    </div>
    """
  end

  @spec cancel_form_popup_message(assigns()) :: rendered()
  def cancel_form_popup_message(assigns) do
    ~H"""
    <div
      :if={@current_user}
      id="edit-form-cancel-confirm"
      role="alertdialog"
      aria-modal="true"
      aria-labelledby="edit-form-cancel-title"
      aria-describedby="edit-form-cancel-description"
      class={[
        "hidden bg-white absolute rounded-lg shadow-md shadow-[#b2b2b2] z-[10000] grid",
        "top-[50%] left-[50%] translate-x-[-50%] translate-y-[-50%]",
        "w-[95%] md:w-[60%] py-4 md:py-8 px-4 md:px-6"
      ]}
      phx-click-away={hide_popup("edit-form-cancel-confirm")}
      phx-window-keydown={hide_popup("edit-form-cancel-confirm")}
      phx-key="escape"
    >
      <.focus_wrap id="edit-form-cancel-focus-wrap" class="grid gap-y-2">
        <.icon name="hero-exclamation-triangle" class="text-[#efd343] h-8 w-8 mx-auto" />
        <h3 id="edit-form-cancel-title" class="font-semibold text-xl text-[#252525] mx-auto">
          Wait a minute!
        </h3>
        <p id="edit-form-cancel-description" class="mx-auto">
          Are you sure you want to leave this page? All changes you've made will be lost.
        </p>
        <div class="flex justify-center items-center gap-x-3 mx-auto w-full">
          <.link
            id="confirm-close-editor-button"
            navigate={~p"/profile"}
            class="text-[#4f4f4f] text-sm text-center rounded-lg w-[30%] py-2 bg-[#eeeeee] hover:bg-[#eae8fd]"
            phx-click={hide_popup("edit-form-cancel-confirm")}
          >
            Close editor
          </.link>
          <button
            type="button"
            class="text-sm text-[#d3cffb] rounded-lg w-[30%] py-2 bg-blue_primary hover:opacity-80"
            phx-click={hide_popup("edit-form-cancel-confirm")}
          >
            Continue writing
          </button>
        </div>
      </.focus_wrap>
    </div>
    """
  end

  @spec copied_link_popup_message(assigns()) :: rendered()
  def copied_link_popup_message(assigns) do
    ~H"""
    <p
      id="copy-confirm-message"
      role="status"
      aria-live="polite"
      class={[
        "sr-only text-[#eae8fd] text-xs bg-[#6d3fc0] rounded-lg drop-shadow-sm px-3 py-3 flex items-center gap-x-1 z-[1000]",
        "fixed bottom-12 left-[50%] translate-x-[-50%] translate-y-[50%]"
      ]}
    >
      <.icon name="hero-check-circle-solid bg-[#b2b2b2]" class="h-4 w-4 fill-[#eae8fd] bg-[#eae8fd]" />
      <span id="copy-confirm-text"></span>
    </p>
    """
  end

  attr :current_user, User
  attr :class, :string, default: nil

  @spec create_drop_button_mobile(assigns()) :: rendered()
  def create_drop_button_mobile(assigns) do
    ~H"""
    <.link
      id="create-drop-btn-mobile"
      aria-label="Create Drop"
      phx-hook="CreateDropButtonMobile"
      class={[
        "bg-[#2f19ee] h-10 w-10 rounded-full fixed bottom-4 right-3 z-[10000] md:hidden flex items-center justify-center hover:opacity-80",
        @class
      ]}
      phx-click={
        if(@current_user,
          do: JS.navigate(~p"/drops/new"),
          else: show_popup("signin-popup-message")
        )
      }
    >
      <.icon name="hero-plus" class="text-[#eae8fd] h-5 w-5" />
    </.link>
    """
  end

  attr :id, :string, required: true
  attr :progress_value, :integer, default: 0
  attr :screenshot, :map, required: true
  attr :target, :any, required: true

  @spec generating_screenshots_popup(assigns()) :: rendered()
  def generating_screenshots_popup(assigns) do
    ~H"""
    <div
      :if={@screenshot.status != :skipped}
      class="bg-white absolute rounded-lg shadow-md shadow-[#b2b2b2] z-[10000] grid top-[48%] left-[50%] translate-x-[-50%] translate-y-[-50%] w-[90%] md:w-[80%] lg:max-w-[45em]"
      id={@id}
      role="dialog"
      aria-modal="true"
      aria-label="Generating code screenshots"
      phx-click-away={hide_popup(@id)}
      phx-window-keydown={hide_popup(@id)}
      phx-key="escape"
      phx-hook="ScreenshotProgress"
      phx-target={@target}
    >
      <.focus_wrap id="screenshot-progress-focus-wrap" class="grid">
        <button
          id="close-screenshot-progress"
          type="button"
          class="bg-black"
          aria-label="Close screenshot progress"
          phx-click={hide_popup(@id)}
        >
          <.icon name="hero-x-mark-solid" class="h-5 w-5 text-gray-600 absolute top-2 right-2" />
        </button>
        <div class="bg-white rounded-lg py-8 text-sm md:text-base text-black text-center mx-auto min-h-[200px] md:min-h-[500px] min-w-[300px] flex flex-col justify-between items-center">
          <p
            :if={@screenshot.status != :completed}
            class="w-[75%] text-sm md:text-base lg:text-lg mx-auto mb-2 font-light"
          >
            Your drop is almost ready! You can close this modal—your drop will continue processing in the background.
          </p>
          <p
            :if={@screenshot.status == :completed}
            class="text-gray-700 font-normal text-lg md:text-xl lg:text-2xl mx-auto"
          >
            Here's your screenshot!
            <span class="text-sm md:text-base lg:text-lg block font-light">
              You can now view and share your drop
            </span>
          </p>

          <div class={[
            "pt-8 min-w-[80%] mx-auto",
            @screenshot.status != :completed &&
              "flex h-[80%] bg-gradient-to-b rounded-lg from-[#4f42d2] to-[#8149d2] my-auto"
          ]}>
            <div
              :if={@screenshot.status != :completed}
              class="mx-auto text-white rounded-lg flex flex-col items-center justify-center space-y-4"
            >
              <.progress_loader />
              <p class="text-base md:text-lg lg:text-xl text-white mx-auto mt-4 mb-6">
                Generating Code Screenshots...
              </p>
            </div>
            <img
              :if={@screenshot.status == :completed}
              src={"#{@screenshot.url}?t=#{System.os_time(:millisecond)}"}
              class="max-w-[80%] rounded-xl mx-auto"
              alt="Generated code screenshot"
            />

            <div
              :if={@screenshot.status == :completed}
              class="text-xs md:text-sm flex justify-center gap-x-4 mt-4"
            >
              <.link
                type="button"
                class="text-[#4f4f4f] rounded-lg py-2 px-4 bg-[#eeeeee] hover:bg-[#eae8fd]"
                phx-click={hide_popup("generating-screenshots-popup")}
                navigate={~p"/drops/#{@screenshot.drop_short_id}/edit"}
              >
                Edit Drop
              </.link>
              <.link
                type="button"
                class="text-[#d3cffb] rounded-lg py-2 px-4 bg-blue_primary hover:opacity-80"
                navigate={~p"/profile"}
              >
                View drops
              </.link>
            </div>
          </div>
        </div>
      </.focus_wrap>
    </div>
    """
  end

  attr :short_id, :string, required: true
  attr :show_separator, :boolean, default: true

  @spec markdown_menu(assigns()) :: rendered()
  def markdown_menu(assigns) do
    ~H"""
    <!-- Markdown Section Divider -->
    <div :if={@show_separator} class="menu-separator" role="separator"></div>

    <!-- Markdown Section Header with Info Icon -->
    <div class="menu-heading relative group">
      <div class="flex items-center gap-2">
        <span>Markdown</span>
        <button
          type="button"
          class="flex items-center rounded cursor-help"
          aria-label="About Markdown"
          aria-describedby={"markdown-help-#{@short_id}"}
        >
          <.icon name="hero-information-circle" class="h-5 w-5" />
        </button>
      </div>
      <!-- Tooltip, anchored to the menu heading so it stays inside the menu width -->
      <div
        id={"markdown-help-#{@short_id}"}
        role="tooltip"
        class="menu-tooltip absolute bottom-full left-0 right-0 mb-1 opacity-0 group-hover:opacity-100 group-focus-within:opacity-100 transition-opacity duration-200 pointer-events-none z-[100001]"
      >
        View this Drop in Markdown format or copy Markdown URL for your AI workflow
      </div>
    </div>

    <!-- View as Markdown -->
    <.link
      href={"/d/#{@short_id}.md"}
      target="_blank"
      class="menu-row justify-between"
    >
      <div class="flex items-center gap-2">
        <Icons.markdown_icon class="h-5 w-5" />
        <span>View as Markdown</span>
      </div>
      <.icon name="hero-arrow-top-right-on-square" class="h-4 w-4" />
    </.link>

    <!-- Copy Markdown URL -->
    <button
      type="button"
      class="menu-row"
      id={"copy-markdown-#{@short_id}"}
      data-clipboard-text={url(~p"/d/#{@short_id}") <> ".md"}
      phx-hook="CopyToClipboard"
    >
      <Icons.clipboard_copy_icon class="h-5 w-5" />
      <span>Copy Markdown URL</span>
    </button>
    """
  end

  @spec copy_prompt(assigns()) :: rendered()
  def copy_prompt(assigns) do
    ~H"""
    <template class="copy-prompt-template">
      <div class="copy-prompt">
        <svg
          width="20"
          height="22"
          viewBox="0 0 20 22"
          fill="none"
          xmlns="http://www.w3.org/2000/svg"
          class="copy-svg"
        >
          <path
            fill-rule="evenodd"
            clip-rule="evenodd"
            d="M13 0.25H8.944C7.106 0.25 5.65 0.25 4.511 0.403C3.339 0.561 2.39 0.893 1.641 1.641C0.893 2.39 0.561 3.339 0.403 4.511C0.25 5.651 0.25 7.106 0.25 8.944V15C0.250024 15.8934 0.568936 16.7575 1.14934 17.4367C1.72974 18.1159 2.53351 18.5657 3.416 18.705C3.553 19.469 3.818 20.121 4.348 20.652C4.95 21.254 5.708 21.512 6.608 21.634C7.475 21.75 8.578 21.75 9.945 21.75H13.055C14.422 21.75 15.525 21.75 16.392 21.634C17.292 21.512 18.05 21.254 18.652 20.652C19.254 20.05 19.512 19.292 19.634 18.392C19.75 17.525 19.75 16.422 19.75 15.055V9.945C19.75 8.578 19.75 7.475 19.634 6.608C19.512 5.708 19.254 4.95 18.652 4.348C18.121 3.818 17.469 3.553 16.705 3.416C16.5657 2.53351 16.1159 1.72974 15.4367 1.14934C14.7575 0.568936 13.8934 0.250024 13 0.25ZM15.13 3.271C14.9779 2.827 14.6909 2.44166 14.3089 2.16893C13.927 1.89619 13.4693 1.74971 13 1.75H9C7.093 1.75 5.739 1.752 4.71 1.89C3.705 2.025 3.125 2.279 2.702 2.702C2.279 3.125 2.025 3.705 1.89 4.711C1.752 5.739 1.75 7.093 1.75 9V15C1.75 15.4693 1.89619 15.927 2.16892 16.3089C2.44166 16.6908 2.827 16.9779 3.271 17.13C3.25 16.52 3.25 15.83 3.25 15.055V9.945C3.25 8.578 3.25 7.475 3.367 6.608C3.487 5.708 3.747 4.95 4.348 4.348C4.95 3.746 5.708 3.488 6.608 3.367C7.475 3.25 8.578 3.25 9.945 3.25H13.055C13.83 3.25 14.52 3.25 15.13 3.271ZM5.408 5.41C5.685 5.133 6.073 4.953 6.808 4.854C7.562 4.753 8.564 4.751 9.999 4.751H12.999C14.434 4.751 15.435 4.753 16.191 4.854C16.925 4.953 17.313 5.134 17.59 5.41C17.867 5.687 18.047 6.075 18.146 6.81C18.247 7.564 18.249 8.566 18.249 10.001V15.001C18.249 16.436 18.247 17.437 18.146 18.193C18.047 18.927 17.866 19.315 17.59 19.592C17.313 19.869 16.925 20.049 16.19 20.148C15.435 20.249 14.434 20.251 12.999 20.251H9.999C8.564 20.251 7.562 20.249 6.807 20.148C6.073 20.049 5.685 19.868 5.408 19.592C5.131 19.315 4.951 18.927 4.852 18.192C4.751 17.437 4.749 16.436 4.749 15.001V10.001C4.749 8.566 4.751 7.564 4.852 6.809C4.951 6.075 5.132 5.687 5.408 5.41Z"
            fill="#EAE8FD"
          />
        </svg>

        <svg
          width="20"
          height="20"
          viewBox="0 0 20 20"
          fill="none"
          xmlns="http://www.w3.org/2000/svg"
          class="copied-svg hidden"
        >
          <path
            d="M7 10L9 12L13 8M19 10C19 14.9706 14.9706 19 10 19C5.02944 19 1 14.9706 1 10C1 5.02944 5.02944 1 10 1C14.9706 1 19 5.02944 19 10Z"
            stroke="#B2B2B2"
            stroke-width="2"
            stroke-linecap="round"
            stroke-linejoin="round"
          />
        </svg>
      </div>
    </template>
    """
  end

  defp progress_loader(assigns) do
    ~H"""
    <div class="relative w-20 h-20 md:w-24 md:h-24 flex items-center justify-center">
      <svg class="h-20 w-20 md:h-24 md:w-24" viewBox="0 0 100 100">
        <circle
          class="progress-background"
          cx="50"
          cy="50"
          r="45"
          stroke="#dddddd"
          stroke-width="8"
          fill="none"
        >
        </circle>
        <circle
          class="progress-bar"
          cx="50"
          cy="50"
          r="45"
          id="progress-circle"
          stroke="#ffffff"
          stroke-width="8"
          stroke-dasharray="282.7"
          stroke-dashoffset="282.7"
          fill="none"
        >
        </circle>
      </svg>
      <div class="percentage" id="percentage">0%</div>
    </div>
    """
  end

  defp create_drop_button(assigns) do
    ~H"""
    <.link
      class={[
        "text-sm tracking-wide px-6 py-2 rounded-lg hidden md:flex items-center gap-x-2",
        @current_user && "text-[#eae8fd] bg-blue_primary hover:opacity-80",
        !@current_user && "text-blue_primary border-blue_primary border-2 hover:bg-[#eae8fd]"
      ]}
      id="create-drop-button"
      phx-click={
        if @current_user,
          do: JS.navigate(~p"/drops/new"),
          else: show_popup("signin-popup-message")
      }
    >
      <span><.icon name="hero-plus" /></span>
      <span>Create Drop</span>
    </.link>
    """
  end

  defp view_notifications_component(assigns) do
    ~H"""
    <section :if={@current_user} class="hover:cursor-pointer">
      <button
        type="button"
        id="notifications-trigger-mobile"
        class="notifications-trigger flex shrink-0 sm:hidden"
        aria-label={notifications_label(@notification_count)}
        aria-expanded="false"
        aria-controls="notifications-container"
        phx-click={toggle_notifications(true)}
      >
        <span class="relative group block w-5 h-5">
          <img
            src={~p"/images/default_notification.svg"}
            class="group-hover:hidden group-active:hidden object-cover"
            alt=""
          />
          <img
            src={~p"/images/hover_notification.svg"}
            class="hidden group-active:hidden group-hover:block object-cover"
            alt=""
          />
          <img
            src={~p"/images/active_notification.svg"}
            class="hidden group-active:block object-cover"
            alt=""
          />
          <span
            :if={@notification_count > 0}
            class="flex justify-center text-[#FFFFFF] text-[10px] w-4 h-4 bg-[#c53030] rounded-full absolute right-[-5px] top-[-4px]"
          >
            <span id="notifications-count">{@notification_count}</span>
          </span>
        </span>
      </button>

      <button
        type="button"
        id="notifications-trigger"
        class="notifications-trigger hidden shrink-0 sm:flex"
        aria-label={notifications_label(@notification_count)}
        aria-expanded="false"
        aria-controls="notifications-container"
        phx-click={toggle_notifications(false)}
      >
        <span class="relative group block w-5 h-5">
          <img
            src={~p"/images/default_notification.svg"}
            class="group-hover:hidden group-active:hidden object-cover"
            alt=""
          />
          <img
            src={~p"/images/hover_notification.svg"}
            class="hidden group-active:hidden group-hover:block object-cover"
            alt=""
          />
          <img
            src={~p"/images/active_notification.svg"}
            class="hidden group-active:block object-cover"
            alt=""
          />
          <span
            :if={@notification_count > 0}
            class="flex justify-center text-[#FFFFFF] text-[10px] w-4 h-4 bg-[#c53030] rounded-full absolute right-[-5px] top-[-4px]"
          >
            <span id="notifications-count-large">{@notification_count}</span>
          </span>
        </span>
      </button>
    </section>
    """
  end

  defp notifications_label(0), do: "Notifications"
  defp notifications_label(count), do: "Notifications, #{count} unread"

  # Opens or closes the notifications panel and keeps aria-expanded on both the
  # mobile and desktop triggers in step with it. On small screens the panel
  # replaces the page body.
  defp toggle_notifications(replace_page_body?) do
    js =
      %JS{}
      |> JS.toggle(to: "#notifications-container")
      |> JS.toggle_attribute({"aria-expanded", "true", "false"}, to: ".notifications-trigger")

    if replace_page_body?, do: JS.toggle(js, to: "#main-page-body"), else: js
  end

  defp drop_page_menu(assigns) do
    ~H"""
    <div
      class="menu-panel hidden opacity-0 absolute right-0 top-full mt-1 z-[100000] transition-opacity duration-200"
      id={"drop-menu-#{@id}"}
      phx-click-away={
        JS.hide(to: "#drop-menu-#{@id}")
        |> JS.add_class("opacity-0", to: "#drop-menu-#{@id}")
        |> JS.set_attribute({"aria-expanded", "false"}, to: "#action-row-menu-btn-#{@id}")
      }
    >
      <!-- Markdown Section -->
      <.markdown_menu short_id={@short_id} show_separator={false} />

      <div :if={@author?} class="menu-separator" role="separator"></div>
      <.link
        :if={@author?}
        navigate={~p"/drops/#{@short_id}/edit"}
        class="menu-row"
        id={"edit-drop-page-#{@id}"}
      >
        <.icon name="hero-pencil" class="h-5 w-5" />
        <span>Edit Drop</span>
      </.link>
    </div>
    """
  end

  attr :end_of_notifications_timeline?, :boolean, required: true
  attr :notifications, :list, required: true
  attr :notification_count, :integer, required: true

  @spec notification_component(assigns()) :: rendered()
  def notification_component(assigns) do
    ~H"""
    <div
      id="notifications-container"
      class="w-full pb-40 h-screen bg-[#FFFFFF] flex flex-col py-4 absolute top-0 right-0 sm:top-16 z-[100] notification-shadow overflow-y-auto hidden sm:w-[26rem] sm:h-[55vh] sm:max-h-[calc(100vh-5rem)] sm:max-w-[calc(100%-1rem)] sm:right-2 md:right-4 sm:border-[0.5px] sm:border-[#CBCBCB] sm:rounded-xl"
    >
      <section class="w-[90%] mx-auto flex justify-between">
        <div class="flex justify-between gap-2 items-stretch">
          <button
            type="button"
            id="close-notifications"
            aria-label="Close notifications"
            phx-click={toggle_notifications(true)}
            class="w-[25%] shrink-0 flex items-center hover:cursor-pointer sm:hidden"
          >
            <img src={~p"/images/back_btn.svg"} alt="" />
          </button>

          <div class="roboto-medium text-[#252525] leading-7 tracking-[0.5%]">
            Notifications
          </div>
        </div>
        <button
          :if={@notification_count > 0}
          type="button"
          id="mark-notifications-as-read"
          phx-click={JS.push("mark_notifications_as_read")}
          class="flex items-center gap-2 hover:cursor-pointer"
        >
          <span class="roboto-regular text-sm text-[#4F4F4F] leading-4">Mark all as read</span>
          <img src={~p"/images/mark.svg"} alt="" class="w-4 h-4" />
        </button>
      </section>
      <section class="border-b-[0.5px] border-[#CBCBCB] mt-4"></section>
      <section>
        <div
          :if={@notification_count == 0}
          class="flex items-center justify-center h-[80vh] sm:h-[40vh]"
        >
          <section class="flex flex-col w-[70%]">
            <div>
              <img
                src={~p"/images/notification.svg"}
                class="w-full h-full object-cover"
                alt=""
              />
            </div>
            <div class="roboto-regular text-center text-[#6b6b6b] leading-7">
              No new notifications at the moment
            </div>
          </section>
        </div>
        <div
          :if={@notification_count > 0}
          id="notifications"
          phx-update="stream"
          class="last:mb-10 border-[#CBCBCB]"
        >
          <div
            :for={{dom_id, notification} <- @notifications}
            id={dom_id}
            class="w-[94%] mx-auto border-b-[0.5px] border-[#CBCBCB] py-4"
          >
            <.notification_card
              actor={notification.actor}
              comment={notification.comment}
              id={notification.id}
              notification_type={notification.type}
              time_created={notification.inserted_at}
            />
          </div>
          <div
            id="notifications-infinite-scroll-marker"
            phx-hook="InfiniteScrollNotifications"
            class="h-3 w-full"
          >
          </div>
        </div>
      </section>
    </div>
    """
  end

  defp notification_card(assigns) do
    ~H"""
    <div class="flex gap-4">
      <section class="shrink-0 pt-1 md:pt-0">
        <img
          src={@actor.avatar || ~p"/images/default-avatar.svg"}
          alt=""
          class="w-11 h-11 rounded-full"
        />
      </section>

      <section class="flex flex-col gap-3 roboto-regular">
        <p class="text-sm leading-5 text-[#252525]">
          {@actor.name} {add_body(@notification_type)} -
          <a
            class="text-[#5947F1] hover:underline hover:cursor-pointer"
            href={
              navigate_to_comment_page(
                @comment,
                @comment.parent_id
              )
            }
          >
            {render_title(@comment.drop.title)}
          </a>
        </p>
        <p class="text-xs text-[#6b6b6b] leading-4">
          {Timex.format!(@time_created, "{relative}", :relative)}
        </p>
      </section>
    </div>
    """
  end

  attr :author?, :boolean, required: true
  attr :bookmarked, :boolean, default: false
  attr :id, :string, required: true
  attr :short_id, :string, required: true
  attr :signed_in?, :boolean, default: false
  attr :slug, :string, required: true

  defp drop_card_menu(assigns) do
    ~H"""
    <div
      class="drop-card-menu menu-panel absolute right-0 bottom-full mb-1 z-[100000] hidden"
      id={"drop-card-menu-#{@id}"}
      phx-click-away={
        JS.hide(to: "#drop-card-menu-#{@id}")
        |> JS.set_attribute({"aria-expanded", "false"}, to: "#drop-card-menu-btn-#{@id}")
      }
    >
      <!-- Sharing Section Header -->
      <div class="menu-heading">
        Sharing
      </div>

      <button
        type="button"
        id={"card-copy-link-menu-#{@id}"}
        data-clipboard-text={url(~p"/d/#{@short_id}/#{@slug}")}
        phx-hook="CopyToClipboard"
        class="menu-row"
      >
        <.icon name="hero-link" class="h-5 w-5" />
        <span>Copy Drop link</span>
      </button>
      <.bookmark_button
        bookmarked={@bookmarked}
        close={close_card_menu(@id)}
        drop_id={@id}
        id={"card-bookmark-#{@id}"}
        signed_in?={@signed_in?}
        variant={:menu}
      />
      <!-- Markdown Section -->
      <.markdown_menu short_id={@short_id} />

      <div :if={@author?} class="menu-separator" role="separator"></div>
      <.link
        :if={@author?}
        navigate={~p"/drops/#{@short_id}/edit"}
        class="menu-row"
        id={"edit-drop-#{@id}"}
      >
        <.icon name="hero-pencil" class="h-5 w-5" />
        <span>Edit Drop</span>
      </.link>
    </div>
    """
  end

  defp navigate_to_comment_page(comment, nil),
    do: ~p"/d/#{comment.drop.short_id}/#{comment.drop.slug}?comment_id=#{comment.id}"

  defp navigate_to_comment_page(comment, parent_id),
    do:
      ~p"/d/#{comment.drop.short_id}/#{comment.drop.slug}?comment_parent_id=#{parent_id}&comment_id=#{comment.id}"

  defp add_body(:comment_on_post), do: "commented on your post"
  defp add_body(:reply_to_comment), do: "replied to your comment on"

  defp slide_menu(assigns) do
    ~H"""
    <div
      class="hidden w-[100%] md:w-[25%] shadow-md shadow-[#c4c1c8] md:rounded-b-md pt-10 pb-4 absolute top-[101%] right-0 md:right-[2rem] grid z-[10000] bg-white"
      id="slide-menu"
    >
      <div class="mx-auto cursor-default">
        <img src={@current_user.avatar} alt="" class="w-16 h-16 rounded-full" />
      </div>
      <p class="text-base mx-auto mt-1 cursor-default">{@current_user.github_username}</p>

      <ul class="mt-6 grid px-3">
        <li>
          <.link href={~p"/profile"} class="menu-row" id="view-user-drops-link">
            <span><Icons.drops_icon /></span>
            <span> My drops </span>
          </.link>
        </li>
        <li>
          <.link href={~p"/bookmarks"} class="menu-row" id="view-bookmarks-link">
            <span><.icon name="hero-bookmark" class="h-6 w-6" /></span>
            <span>Bookmarks</span>
          </.link>
        </li>
        <li>
          <.link
            href={~p"/u/#{@current_user.short_id}"}
            class="menu-row"
            id="view-public-profile-link"
          >
            <span><.icon name="hero-user-circle" class="h-6 w-6" /></span>
            <span>View public profile</span>
          </.link>
        </li>
        <li class="menu-separator" aria-hidden="true"></li>
        <li>
          <.link href={~p"/auth/logout"} class="menu-row">
            <span><Icons.sign_out_icon /></span>
            <span>Sign out</span>
          </.link>
        </li>
      </ul>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :short_id, :string, required: true
  attr :slug, :string, required: true

  slot :inner_text

  defp drop_card_action_default(assigns) do
    ~H"""
    <button
      type="button"
      id={"card-copy-link-#{@id}"}
      aria-label="Copy Drop link"
      data-clipboard-text={url(~p"/d/#{@short_id}/#{@slug}")}
      phx-hook="CopyToClipboard"
      class={[
        "relative z-10 text-[#6b6b6b] hover:text-[#5947F1]",
        @inner_text && "flex items-center justify-center gap-x-2"
      ]}
    >
      <.icon name="hero-link-solid" class="h-4 w-4 md:h-6 md:w-6" />
      {render_slot(@inner_text)}
    </button>
    """
  end

  attr :bookmarked, :boolean, default: false
  attr :close, JS, default: %JS{}
  attr :drop_id, :string, required: true
  attr :id, :string, required: true
  attr :signed_in?, :boolean, default: false
  attr :variant, :atom, values: [:menu, :page], required: true

  @doc """
  The private Bookmark control, shared by the Drop card menu and the Drop page.

  It is a toggle button: `aria-pressed` is `true` when the viewer has saved the
  Drop. A signed-in viewer's click pushes `toggle_bookmark` (handled by
  `ElixirDropsWeb.LiveHelpers`); a visitor's click opens the sign-in dialog and
  saves nothing.
  """
  @spec bookmark_button(assigns()) :: rendered()
  def bookmark_button(assigns) do
    ~H"""
    <button
      type="button"
      id={@id}
      aria-pressed={to_string(@bookmarked)}
      aria-label={@variant == :page && "Bookmark"}
      phx-click={bookmark_click(@signed_in?, @drop_id, @bookmarked, @close)}
      class={
        if @variant == :menu,
          do: "menu-row",
          else: "flex items-center gap-2 text-[#6b6b6b] hover:text-[#5947F1] cursor-pointer"
      }
    >
      <.icon
        name={if @bookmarked, do: "hero-bookmark-solid", else: "hero-bookmark"}
        class="h-5 w-5"
      />
      <span class={@variant == :page && "hidden md:inline text-sm"}>Bookmark</span>
    </button>
    """
  end

  defp bookmark_click(false, _drop_id, _bookmarked, close),
    do: show_popup(close, "signin-popup-message")

  defp bookmark_click(true, drop_id, bookmarked, close),
    do: JS.push(close, "toggle_bookmark", value: %{drop_id: drop_id, saved: !bookmarked})

  defp close_card_menu(id) do
    menu = JS.hide(%JS{}, to: "#drop-card-menu-#{id}")
    JS.set_attribute(menu, {"aria-expanded", "false"}, to: "#drop-card-menu-btn-#{id}")
  end

  defp hide_welcome_message do
    %JS{}
    |> JS.hide(to: "#welcome-message")
    |> JS.add_class("shadow-md shadow-[#c4c0c8]", to: ".header")
    |> JS.dispatch("hide-welcome-message", to: "#welcome-message")
  end

  @spec show_popup(javascript(), selector()) :: javascript()
  def show_popup(js \\ %JS{}, pop_up_message_id) do
    js
    |> JS.push_focus()
    |> JS.remove_class(@hidden_class, to: "##{pop_up_message_id}")
    |> JS.add_class(@popup_class, to: ".drops-container")
    |> JS.add_class(@popup_class, to: ".drop-form")
    |> JS.focus_first(to: "##{pop_up_message_id}")
  end

  @spec hide_popup(selector()) :: javascript()
  def hide_popup(pop_up_message_id) do
    %JS{}
    |> JS.add_class(@hidden_class, to: "##{pop_up_message_id}")
    |> JS.remove_class(@popup_class, to: ".drops-container")
    |> JS.remove_class(@popup_class, to: ".drop-form")
    |> JS.add_class(@hidden_class, to: ".drops-editor-overlay")
    |> JS.pop_focus()
  end

  @spec to_html(html()) :: Phoenix.HTML.safe()
  def to_html(markdown) do
    markdown
    |> MDEx.to_html(
      features: [syntax_highlight_theme: "onedark"],
      extension: [
        strikethrough: true,
        underline: true,
        tagfilter: true,
        table: true,
        autolink: true,
        tasklist: true,
        footnotes: true,
        shortcodes: true
      ],
      parse: [
        smart: true,
        relaxed_tasklist_matching: true,
        relaxed_autolinks: true
      ],
      render: [
        github_pre_lang: true,
        escape: true
      ]
    )
    |> raw()
  end

  @spec loading_spinner(map()) :: Phoenix.LiveView.Rendered.t()
  def loading_spinner(assigns) do
    ~H"""
    <svg
      class="animate-spin h-8 w-8 text-white"
      xmlns="http://www.w3.org/2000/svg"
      fill="none"
      viewBox="0 0 24 24"
    >
      <circle class="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" stroke-width="4">
      </circle>
      <path
        class="opacity-75"
        fill="currentColor"
        d="M4 12a8 8 0 018-8V0C5.373 0 0 5.373 0 12h4zm2 5.291A7.962 7.962 0 014 12H0c0 3.042 1.135 5.824 3 7.938l3-2.647z"
      >
      </path>
    </svg>
    """
  end

  @spec plain_title(String.t() | nil) :: String.t()
  def plain_title(title), do: MarkdownPlainText.strip(title)

  @spec render_title(String.t() | nil) :: Phoenix.HTML.safe()
  def render_title(nil), do: Phoenix.HTML.raw("")

  def render_title(title) when is_binary(title) do
    title
    |> split_inline_code()
    |> Enum.map_join(fn
      {:code, code} ->
        "<code>" <> escape_html(code) <> "</code>"

      {:text, text} ->
        escape_html(text)
    end)
    |> raw()
  end

  defp split_inline_code(text) do
    ~r/`([^`]+)`/
    |> Regex.split(text, include_captures: true, trim: true)
    |> Enum.map(fn part ->
      case Regex.run(~r/^`([^`]+)`$/, part) do
        [_full, code] -> {:code, code}
        nil -> {:text, part}
      end
    end)
  end

  defp escape_html(text) do
    text
    |> Phoenix.HTML.html_escape()
    |> Phoenix.HTML.safe_to_string()
  end

  @doc false
  @spec preview_text(String.t()) :: String.t()
  def preview_text(markdown), do: get_preview_text(markdown)

  defp get_preview_text(markdown) when is_binary(markdown) do
    {before_fence, had_fence?} = split_at_code_fence(markdown)

    text =
      before_fence
      |> String.trim()
      |> strip_markdown()

    cond do
      String.length(text) > 150 ->
        text
        |> String.slice(0, 150)
        |> String.trim_trailing()
        |> maybe_add_ellipsis()

      had_fence? ->
        maybe_add_ellipsis(text)

      true ->
        text
    end
  end

  defp split_at_code_fence(markdown) do
    case String.split(markdown, "```", parts: 2) do
      [before_fence, _rest] -> {before_fence, true}
      [whole] -> {whole, false}
    end
  end

  defp maybe_add_ellipsis(""), do: ""

  defp maybe_add_ellipsis(text) do
    if String.ends_with?(text, [".", "!", "?"]) do
      text
    else
      text <> "..."
    end
  end

  defp strip_markdown(text) do
    text
    # Remove links but keep the text
    |> String.replace(~r/\[([^\]]+)\]\([^)]+\)/, "\\1")
    # Remove bold emphasis markers (** or __)
    |> String.replace(~r/(\*\*|__)(.*?)\1/, "\\2")
    # Remove italic emphasis markers (* or _) but only when they wrap words
    # This preserves underscores in snake_case names
    |> String.replace(~r/(?<!\w)\*([^\*]+)\*(?!\w)/, "\\1")
    |> String.replace(~r/(?<!\w)_([^_]+)_(?!\w)/, "\\1")
    # Remove headers
    |> String.replace(~r/^#+\s+/m, "")
    # Remove blockquotes
    |> String.replace(~r/^>\s+/m, "")
    # Remove horizontal rules
    |> String.replace(~r/^---+$/m, "")
    # Remove inline code
    |> String.replace(~r/`([^`]+)`/, "\\1")
    # Clean up extra whitespace
    |> String.replace(~r/\n{3,}/, "\n\n")
    |> String.trim()
  end

  attr :current_user, User
  attr :live?, :boolean, default: true
  attr :search_query, :string, required: true
  attr :search_suggestions, :list, required: true
  attr :show_suggestions?, :boolean, required: true

  @spec search_input_desktop(assigns()) :: rendered()
  def search_input_desktop(assigns) do
    ~H"""
    <div id="desktop-search-input" class="relative w-full" phx-hook={@live? && "SearchSuggestions"}>
      <form
        action={!@live? && ~p"/"}
        phx-submit={
          @live? && JS.push("navbar_search_submit") |> JS.hide(to: "#navbar-search-dropdown")
        }
        class="relative"
      >
        <label for="desktop-search-query" class="sr-only">Search Drops</label>
        <input
          id="desktop-search-query"
          type="text"
          name={if @live?, do: "query", else: "q"}
          value={@search_query}
          placeholder="Search Drops"
          phx-change={@live? && "load_navbar_suggestions"}
          role={@live? && "combobox"}
          aria-autocomplete={@live? && "list"}
          aria-controls={@live? && "navbar-search-dropdown"}
          aria-expanded={@live? && to_string(@show_suggestions? and @search_suggestions != [])}
          class={[
            "w-full px-4 py-2 pl-10 pr-10 bg-white rounded-lg",
            "remove-outline border border-gray-500 focus:border-[#5947F1]",
            "placeholder-gray-500 text-sm"
          ]}
        />
        <.icon
          name="hero-magnifying-glass"
          class="absolute left-3 top-1/2 -translate-y-1/2 h-4 w-4 text-gray-500"
        />
        <button
          :if={@search_query != ""}
          type="button"
          aria-label="Clear search"
          phx-click="clear_search"
          class="absolute right-3 top-1/2 -translate-y-1/2 p-1 hover:bg-gray-100 rounded cursor-pointer"
        >
          <.icon name="hero-x-mark" class="h-4 w-4 text-gray-500 hover:text-gray-600" />
        </button>
      </form>
      <!-- Search Suggestions Dropdown -->
      <div
        :if={@show_suggestions? and @search_suggestions != []}
        id="navbar-search-dropdown"
        class={[
          "absolute top-full left-0 right-0 mt-1 bg-white rounded-lg shadow-lg border border-gray-200 z-50",
          "max-h-80 overflow-y-auto"
        ]}
      >
        <div class="py-2" role="listbox" aria-label="Search suggestions">
          <div
            :for={{suggestion, index} <- Enum.with_index(@search_suggestions)}
            id={"navbar-search-option-#{index}"}
            class="px-4 py-2 hover:bg-gray-50 cursor-pointer group"
            role="option"
            aria-selected="false"
            phx-click={
              JS.push("navbar_search_submit", value: %{query: suggestion.query})
              |> JS.hide(to: "#navbar-search-dropdown")
            }
          >
            <div class="flex items-center justify-between">
              <div class="flex items-center gap-2">
                <.icon
                  :if={suggestion.type == :history}
                  name="hero-clock"
                  class="h-4 w-4 text-gray-500"
                />
                <.icon
                  :if={suggestion.type == :popular}
                  name="hero-magnifying-glass"
                  class="h-4 w-4 text-gray-500"
                />
                <span class="text-sm text-gray-800">{suggestion.query}</span>
              </div>
              <button
                :if={suggestion.type == :history}
                type="button"
                aria-label={"Delete search history entry: #{suggestion.query}"}
                class="opacity-0 group-hover:opacity-100 group-focus-within:opacity-100 focus:opacity-100 p-1 hover:bg-gray-200 rounded"
                phx-click={
                  JS.push("delete_navbar_search_history", value: %{id: suggestion.id})
                  |> JS.show(to: "#navbar-search-dropdown")
                }
              >
                <.icon name="hero-trash" class="h-3 w-3 text-gray-500" />
              </button>
            </div>
          </div>
        </div>
      </div>
    </div>
    """
  end

  attr :current_user, User
  attr :live?, :boolean, default: true
  attr :search_query, :string, required: true
  attr :search_suggestions, :list, required: true
  attr :show_suggestions?, :boolean, required: true

  @spec search_overlay_mobile(assigns()) :: rendered()
  def search_overlay_mobile(assigns) do
    ~H"""
    <div
      id="search-overlay"
      class="hidden fixed top-0 left-0 right-0 z-[60] bg-white shadow-lg"
      phx-hook="MobileSearchOverlay"
    >
      <!-- Search bar matching Figma design -->
      <div id="mobile-search-wrapper" class="relative">
        <div
          id="mobile-search-input"
          class="flex items-center gap-4 px-4 py-3 bg-white"
          phx-hook={@live? && "SearchSuggestions"}
        >
          <button
            type="button"
            id="search-overlay-close"
            aria-label="Close search"
            class="p-1 text-gray-600 hover:text-gray-900"
            phx-click={JS.hide(to: "#search-overlay")}
          >
            <.icon name="hero-arrow-left" class="h-6 w-6" />
          </button>

          <form
            action={!@live? && ~p"/"}
            phx-submit={@live? && JS.push("search_submit") |> JS.hide(to: "#search-overlay")}
            class="flex-1 relative"
          >
            <input
              type="text"
              name={if @live?, do: "query", else: "q"}
              value={@search_query}
              placeholder="Search Drops"
              phx-change={@live? && "load_suggestions"}
              phx-focus={@live? && "focus_search_input"}
              phx-blur={@live? && "blur_search_input"}
              aria-label="Search Drops"
              role={@live? && "combobox"}
              aria-autocomplete={@live? && "list"}
              aria-controls={@live? && "mobile-search-dropdown"}
              aria-expanded={@live? && to_string(@show_suggestions? and @search_suggestions != [])}
              class={[
                "w-full px-4 py-2 pl-10 pr-10 bg-white rounded-lg",
                "border border-gray-500 focus:border-[#5947F1]",
                "placeholder-gray-500 text-base"
              ]}
              autofocus
            />
            <.icon
              name="hero-magnifying-glass"
              class="absolute left-3 top-1/2 -translate-y-1/2 h-5 w-5 text-gray-500"
            />
            <button
              :if={@search_query != ""}
              type="button"
              aria-label="Clear search"
              phx-click="clear_search"
              class="absolute right-3 top-1/2 -translate-y-1/2 p-1 hover:bg-gray-100 rounded cursor-pointer"
            >
              <.icon name="hero-x-mark" class="h-5 w-5 text-gray-500 hover:text-gray-600" />
            </button>
          </form>
        </div>
        <!-- Search Suggestions -->
        <div
          :if={@show_suggestions? and @search_suggestions != []}
          id="mobile-search-dropdown"
          role="listbox"
          aria-label="Search suggestions"
          class="absolute top-full left-0 right-0 bg-white border-t border-gray-200 max-h-80 overflow-y-auto"
        >
          <div
            :for={{suggestion, index} <- Enum.with_index(@search_suggestions)}
            id={"mobile-search-option-#{index}"}
            class="px-4 py-3 hover:bg-gray-50 cursor-pointer group"
            role="option"
            aria-selected="false"
            phx-click="search_submit"
            phx-value-query={suggestion.query}
          >
            <div class="flex items-center justify-between">
              <div class="flex items-center gap-3">
                <.icon
                  :if={suggestion.type == :history}
                  name="hero-clock"
                  class="h-5 w-5 text-gray-500"
                />
                <.icon
                  :if={suggestion.type == :popular}
                  name="hero-magnifying-glass"
                  class="h-5 w-5 text-gray-500"
                />
                <span class="text-base text-gray-800">{suggestion.query}</span>
              </div>
              <button
                :if={suggestion.type == :history}
                type="button"
                aria-label={"Delete search history entry: #{suggestion.query}"}
                class="opacity-0 group-hover:opacity-100 group-focus-within:opacity-100 focus:opacity-100 p-2 hover:bg-gray-200 rounded"
                phx-click="delete_search_history"
                phx-value-id={suggestion.id}
                phx-stop-propagation="true"
              >
                <.icon name="hero-trash" class="h-4 w-4 text-gray-500" />
              </button>
            </div>
          </div>
        </div>
      </div>
    </div>
    """
  end

  attr :search_query, :string, required: true
  attr :suggested_searches, :list, default: []

  @spec no_results(assigns()) :: rendered()
  def no_results(assigns) do
    ~H"""
    <!-- No search results - matches Figma design exactly -->
    <div class="flex flex-col items-center justify-center min-h-[60vh] px-4 py-8">
      <div class="w-full max-w-[772px] flex flex-col items-center gap-8">
        <!-- Main Illustration - Drop Card with Magnifying Glass -->
        <div class="relative w-[392px] h-[345px] rounded-[16px]">
          <!-- Drop Card Component -->
          <div class="absolute left-1/2 top-[49px] transform -translate-x-1/2 w-[258px] bg-white rounded-[9px] shadow-[0px_3px_14px_0px_rgba(19,0,33,0.12)] p-[15px] flex flex-col gap-[19px]">
            <!-- Drop Card Background with gradient and code elements -->
            <div class="relative w-[233px] h-[150px] rounded-[13px] bg-gradient-to-b from-[#eae8fd80] from-[40%] to-[#bfb8fa66] to-[116%] overflow-hidden">
              <!-- Background decorative elements -->
              <img
                src={~p"/images/no-results-group1.svg"}
                alt=""
                class="absolute bottom-[65%] left-[0%] right-[71%] top-[-18%]"
              />
              <img
                src={~p"/images/no-results-group2.svg"}
                alt=""
                class="absolute bottom-[-9%] left-[0%] right-[75%] top-[62%]"
              />
              <img
                src={~p"/images/no-results-group3.svg"}
                alt=""
                class="absolute bottom-[-25%] left-[17%] right-[-8%] top-[-46%]"
              />
            </div>
            <!-- Code Block Representation -->
            <div class="bg-white rounded-[5px] shadow-[0px_1.78px_7.12px_0px_rgba(0,0,0,0.12)] p-[9px] flex flex-col gap-[5px]">
              <div class="bg-[#eae8fd] h-[4px] w-[212px]"></div>
              <div class="bg-[#eae8fd] h-[4px] w-[133px]"></div>
              <div class="bg-[#eae8fd] h-[4px] w-[122px]"></div>
              <div class="bg-[#eae8fd] h-[4px] w-[103px]"></div>
            </div>
          </div>
          <!-- Magnifying Glass Illustration -->
          <img
            src={~p"/images/no-results-magnifier.svg"}
            alt=""
            class="absolute bottom-[4%] left-[-7%] w-[131px] h-[81px] transform rotate-[340deg]"
          />
        </div>
        <!-- Text Content -->
        <div class="w-full flex flex-col items-center gap-8">
          <!-- Main Message -->
          <div class="w-full min-w-full text-center">
            <p class="font-normal text-[28px] leading-[40px] text-[#6b6b6b] tracking-[0.07px] mb-0">
              Sorry we couldn't find any results for this search.
            </p>
            <p class="font-normal text-[28px] leading-[40px] text-[#6b6b6b] tracking-[0.07px]">
              Try searching any of these.
            </p>
          </div>
          <!-- Suggested Search Links -->
          <div
            :if={@suggested_searches != []}
            class="flex flex-col gap-[33px] items-center justify-center w-full"
          >
            <!-- First row of suggestions -->
            <div class="flex flex-row gap-6 items-center justify-center w-full font-normal text-[20px] leading-[24px]">
              <.link
                :for={suggestion <- Enum.take(@suggested_searches, 3)}
                href={~p"/?q=#{suggestion}"}
                class="text-[#5947f1] hover:underline whitespace-nowrap"
              >
                {String.capitalize(suggestion)}
              </.link>
            </div>
            <!-- Second row of suggestions -->
            <div
              :if={length(@suggested_searches) > 3}
              class="flex flex-row gap-6 items-center justify-center font-normal text-[20px] leading-[24px]"
            >
              <.link
                :for={suggestion <- Enum.drop(@suggested_searches, 3) |> Enum.take(2)}
                href={~p"/?q=#{suggestion}"}
                class="text-[#5947f1] hover:underline whitespace-nowrap"
              >
                {String.capitalize(suggestion)}
              </.link>
            </div>
          </div>
        </div>
      </div>
    </div>
    """
  end
end
