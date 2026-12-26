defmodule ElixirDrops.MarkdownPlainText do
  @moduledoc """
  Converts Markdown text into single-line plain text by stripping formatting syntax.
  """

  @type input :: String.t() | nil
  @type plain_text :: String.t()

  @doc """
  Strips Markdown syntax from the given text and collapses whitespace.
  """
  @spec strip(input()) :: plain_text()
  def strip(markdown) when is_binary(markdown) do
    markdown
    |> String.replace(~r/```[\s\S]*?```/, " ")
    |> String.replace(~r/!\[([^\]]*)\]\([^\)]+\)/, "")
    |> String.replace(~r/\[([^\]]+)\]\([^\)]+\)/, "\\1")
    |> String.replace(~r/`([^`]+)`/, "\\1")
    |> String.replace(~r/(\*\*|__)(.*?)\1/, "\\2")
    |> String.replace(~r/(?<!\w)\*([^\*]+)\*(?!\w)/, "\\1")
    |> String.replace(~r/(?<!\w)_([^_]+)_(?!\w)/, "\\1")
    |> String.replace("~~", "")
    |> String.replace(~r/^\s{0,3}#+\s+/m, "")
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
  end

  def strip(_other), do: ""
end
