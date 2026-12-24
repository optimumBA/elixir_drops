defmodule ElixirDropsWeb do
  @moduledoc """
  The entrypoint for defining your web interface, such
  as controllers, components, channels, and so on.

  This can be used in your application as:

      use ElixirDropsWeb, :controller
      use ElixirDropsWeb, :html

  The definitions below will be executed for every controller,
  component, etc, so keep them short and clean, focused
  on imports, uses and aliases.

  Do NOT define functions inside the quoted expressions
  below. Instead, define additional modules and import
  those modules here.
  """

  def static_paths, do: ~w(assets fonts images favicon.ico llms.txt robots.txt sitemap.xml)

  def router do
    quote do
      use Phoenix.Router, helpers: false

      # Import common connection and controller functions to use in pipelines
      import Phoenix.Controller
      import Phoenix.LiveView.Router
      import Plug.Conn
    end
  end

  def channel do
    quote do
      use Phoenix.Channel
    end
  end

  def controller do
    quote do
      use Phoenix.Controller, formats: [:html, :json]

      import ElixirDropsWeb.Gettext
      import Plug.Conn

      unquote(verified_routes())
    end
  end

  def live_view do
    quote do
      use Phoenix.LiveView

      unquote(html_helpers())

      # Runs on every WebSocket connect (cold, warm/resumed, and reconnect). The
      # default grants the connected process Ecto sandbox access in tests; it is a
      # no-op otherwise. LiveViews that define their own on_connect/1 should call
      # `super(socket)` so sandbox access still happens under :resume, where the
      # on_mount hooks are skipped on the warm connect.
      @impl Phoenix.LiveView
      def on_connect(socket), do: {:ok, ElixirDropsWeb.LiveAcceptance.allow_sandbox(socket)}

      defoverridable on_connect: 1
    end
  end

  def live_component do
    quote do
      use Phoenix.LiveComponent

      unquote(html_helpers())
    end
  end

  def html do
    quote do
      use Phoenix.Component

      # Import convenience functions from controllers
      import Phoenix.Controller,
        only: [get_csrf_token: 0, view_module: 1, view_template: 1]

      # Include general helpers for rendering HTML
      unquote(html_helpers())
    end
  end

  defp html_helpers do
    quote do
      # HTML escaping functionality
      import Phoenix.HTML
      # Core UI components and translation
      import ElixirDropsWeb.CoreComponents
      import ElixirDropsWeb.CustomInputComponents
      import ElixirDropsWeb.Gettext
      import ElixirDropsWeb.SeoMetaTagsComponent

      # Common modules used in templates
      alias ElixirDropsWeb.Layouts
      alias Phoenix.LiveView.JS

      # Routes generation with the ~p sigil
      unquote(verified_routes())
    end
  end

  def verified_routes do
    quote do
      use Phoenix.VerifiedRoutes,
        endpoint: ElixirDropsWeb.Endpoint,
        router: ElixirDropsWeb.Router,
        statics: ElixirDropsWeb.static_paths()
    end
  end

  @doc """
  When used, dispatch to the appropriate controller/live_view/etc.
  """
  defmacro __using__(which) when is_atom(which) do
    apply(__MODULE__, which, [])
  end
end
