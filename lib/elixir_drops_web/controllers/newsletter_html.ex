defmodule ElixirDropsWeb.NewsletterHTML do
  @moduledoc """
  HTML templates for newsletter subscription confirmation and unsubscribe flows.
  """

  use ElixirDropsWeb, :html

  alias ElixirDropsWeb.Icons

  embed_templates "newsletter_html/*"
end
