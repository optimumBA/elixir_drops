defmodule ElixirDrops.StructuredDataDescription do
  @moduledoc """
  Builds safe, bounded plain-text descriptions and script-safe text for JSON-LD structured data.
  """

  alias ElixirDrops.MarkdownPlainText

  @max_length 160

  @type input :: String.t() | nil
  @type safe_text :: String.t()

  @doc """
  Converts a Markdown drop body into a script-safe plain-text description bounded to 160 characters.
  """
  @spec from_body(input()) :: safe_text()
  def from_body(body) do
    body
    |> MarkdownPlainText.strip()
    |> escape_script_tags()
    |> String.slice(0, @max_length)
  end

  @doc """
  Escapes script tags and dangerous URI schemes for safe embedding inside JSON-LD script blocks.
  """
  @spec escape_script_tags(input()) :: safe_text()
  def escape_script_tags(text) when is_binary(text) do
    text
    |> String.replace(~r/<\/script>/i, "<\\/script>", global: true)
    |> String.replace(~r/<script/i, "<\\u0073cript", global: true)
    |> String.replace(~r/javascript:/i, "javascript\\u003a", global: true)
    |> String.replace(~r/vbscript:/i, "vbscript\\u003a", global: true)
    |> String.replace(~r/data:/i, "data\\u003a", global: true)
    |> String.replace(~r/&lt;\/script&gt;/i, "&lt;\\/script&gt;", global: true)
  end

  def escape_script_tags(_text), do: ""
end
