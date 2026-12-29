defmodule ElixirDropsWeb.NewsletterHTML do
  @moduledoc """
  HTML templates for newsletter subscription confirmation and unsubscribe flows.
  """

  use ElixirDropsWeb, :html

  embed_templates "newsletter_html/*"
end
