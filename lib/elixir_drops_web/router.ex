defmodule ElixirDropsWeb.Router do
  use ElixirDropsWeb, :router

  import ElixirDropsWeb.UserAuth

  pipeline :browser do
    plug ElixirDropsWeb.Plugs.MarkdownInterceptor
    plug :accepts, ["html"]
    plug :fetch_session
    plug :put_welcome_message_flag
    plug :fetch_live_flash
    plug :put_root_layout, html: {ElixirDropsWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_user
  end

  # Copies the `show_welcome_message` cookie into the session so the LiveView dead
  # render (via the :maybe_show_welcome_message on_mount hook) can read it. The
  # cookie is managed client-side by assets/js/hooks/welcome_message.js. Absent
  # cookie defaults to showing the welcome message to first-time visitors.
  defp put_welcome_message_flag(conn, _opts) do
    conn = Plug.Conn.fetch_cookies(conn)
    show? = Map.get(conn.cookies, "show_welcome_message") != "false"
    Plug.Conn.put_session(conn, "show_welcome_message", show?)
  end

  pipeline :canonical_drop_slug do
    plug ElixirDropsWeb.Plugs.CanonicalDropSlug
  end

  pipeline :sponsor_redirect do
    plug :fetch_session
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_user
  end

  scope "/go/appsignal", ElixirDropsWeb do
    pipe_through :sponsor_redirect
    get "/:placement", SponsorRedirectController, :show
  end

  pipeline :markdown do
    plug :accepts, ["markdown", "text"]
    plug :put_resp_content_type, "text/markdown"
  end

  # Markdown pipeline for .md requests only
  scope "/", ElixirDropsWeb do
    pipe_through :markdown

    get "/index.md", MarkdownController, :index
  end

  # RSS feed routes outside :browser so no session cookie is set and any Accept header works
  scope "/", ElixirDropsWeb do
    get "/feed.xml", FeedController, :index
    get "/rss.xml", FeedController, :redirect_to_feed
  end

  scope "/", ElixirDropsWeb do
    pipe_through :browser

    get "/archive", ArchiveController, :index
    get "/d/:short_id", Plugs.CanonicalDropSlug, :show
    get "/sponsors", SponsorsController, :index
    get "/tags/:tag", TopicController, :show
    post "/subscribe", NewsletterController, :create
    get "/subscribe/confirm/:token", NewsletterController, :show_confirm
    post "/subscribe/confirm/:token", NewsletterController, :confirm
    get "/unsubscribe/:token", NewsletterController, :show_unsubscribe
    post "/unsubscribe/:token", NewsletterController, :unsubscribe
  end

  scope "/", ElixirDropsWeb do
    pipe_through [:browser, :require_authenticated_user]

    live_session :require_authenticated_user,
      on_mount:
        Enum.filter(
          [
            if(Application.compile_env(:elixir_drops, :sql_sandbox),
              do: {ElixirDropsWeb.LiveAcceptance, :default}
            ),
            {ElixirDropsWeb.UserAuth, :ensure_authenticated},
            {ElixirDropsWeb.UserAuth, :assign_current_user},
            {ElixirDropsWeb.NavbarSearchHook, :navbar_search},
            {ElixirDropsWeb.LiveHelpers, :assign_notifications}
          ],
          & &1
        ) do
      live "/profile", UserDropLive.Index, :index
      live "/bookmarks", BookmarkLive.Index, :index

      live "/drops/:short_id/edit", UserDropLive.Index, :edit
      live "/drops/new", UserDropLive.Index, :new
    end
  end

  scope "/", ElixirDropsWeb do
    pipe_through :browser

    live_session :default,
      on_mount:
        Enum.filter(
          [
            if(Application.compile_env(:elixir_drops, :sql_sandbox),
              do: {ElixirDropsWeb.LiveAcceptance, :default}
            ),
            {ElixirDropsWeb.LiveHelpers, :maybe_show_welcome_message},
            {ElixirDropsWeb.UserAuth, :assign_current_user},
            {ElixirDropsWeb.NavbarSearchHook, :navbar_search},
            {ElixirDropsWeb.LiveHelpers, :assign_notifications}
          ],
          & &1
        ) do
      live "/", DropLive.Index, :index
      live "/u/:short_id", ProfileLive.Show, :index
      live "/u/:short_id/drops", ProfileLive.Show, :drops
      live "/u/:short_id/comments", ProfileLive.Show, :comments
      get "/d/:id/code_snippet", CodeSnippetController, :index

      # Declared after the code snippet route, which it would otherwise match.
      scope "/" do
        pipe_through :canonical_drop_slug

        live "/d/:short_id/:slug", DropLive.Show, :show
      end
    end
  end

  # Only providers configured for Ueberauth are routed; any other /auth/* path
  # matches no route and gets the normal 404 page.
  @auth_providers :ueberauth
                  |> Application.compile_env(Ueberauth)
                  |> Keyword.fetch!(:providers)
                  |> Keyword.keys()

  scope "/auth", ElixirDropsWeb do
    pipe_through :browser

    get "/logout", GithubAuthController, :logout

    for provider <- @auth_providers do
      get "/#{provider}", GithubAuthController, :request
      get "/#{provider}/callback", GithubAuthController, :callback
    end
  end

  # Other scopes may use custom stacks.
  # scope "/api", ElixirDropsWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:elixir_drops, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: ElixirDropsWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
      get "/auth/:user_id", ElixirDropsWeb.DevAuthController, :enable
    end
  end

  resources "/health", ElixirDropsWeb.HealthController, only: [:index]
end
