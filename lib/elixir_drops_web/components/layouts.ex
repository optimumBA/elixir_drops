defmodule ElixirDropsWeb.Layouts do
  @moduledoc """
  This module holds different layouts used by your application.

  See the `layouts` directory for all templates available.
  The "root" layout is a skeleton rendered as part of the
  application router. The "app" layout is set as the default
  layout on both `use ElixirDropsWeb, :controller` and
  `use ElixirDropsWeb, :live_view`.
  """
  use ElixirDropsWeb, :html

  @type assigns :: map()
  @type rendered :: Phoenix.LiveView.Rendered.t()

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """

  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://hexdocs.pm/phoenix/scopes.html)"

  slot :inner_block, required: true

  @spec app(assigns()) :: rendered()
  def app(assigns) do
    ~H"""
    <main class="min-h-[100vh] w-full">
      <div class="h-full">
        <.flash_group flash={@flash} />
        {render_slot(@inner_block)}
      </div>
    </main>
    <footer class="border-t border-[#e8e6ee] py-6">
      <div class="mx-auto max-w-3xl px-6 text-center sm:px-8">
        <.link href={~p"/sponsors"} class="text-sm font-medium text-[#656565] hover:text-[#5947F1]">
          Sponsorship
        </.link>
      </div>
    </footer>
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  @spec flash_group(assigns()) :: rendered()
  def flash_group(assigns) do
    ~H"""
    <div id={@id}>
      <.flash kind={:info} title={gettext("Success")} flash={@flash} />
      <.flash kind={:error} title={gettext("Error")} flash={@flash} />
      <.flash
        id="client-error"
        phx-no-format
        kind={:error}
        title={gettext("Connection lost")}
        phx-disconnected={show(".phx-client-error #client-error")}
        phx-connected={hide("#client-error")}
        hidden
      >
        {gettext("Reconnecting. If you just saved something, check that it saved before trying again.")}
        <.icon name="hero-arrow-path" class="ml-1 h-3 w-3 animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        phx-no-format
        kind={:error}
        title={gettext("Server error")}
        phx-disconnected={show(".phx-server-error #server-error")}
        phx-connected={hide("#server-error")}
        hidden
      >
        {gettext("Reconnecting to the server. If you just saved something, check that it saved before trying again.")}
        <.icon name="hero-arrow-path" class="ml-1 h-3 w-3 animate-spin" />
      </.flash>
    </div>
    """
  end
end
