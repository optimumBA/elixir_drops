defmodule ElixirDrops.Newsletter.Email do
  @moduledoc """
  Email builders for newsletter double-opt-in confirmation and weekly digests.
  """

  import Swoosh.Email

  alias ElixirDrops.Drops.Drop

  @type drop :: Drop.t()
  @type drop_url_fun :: (String.t() -> String.t())
  @type email :: Swoosh.Email.t()
  @type text :: String.t()

  @confirm_subject "Confirm your ElixirDrops weekly digest"
  @digest_intro "Here are the ElixirDrops published in the past 7 days:"
  @digest_subject "ElixirDrops weekly digest"
  @sender {"ElixirDrops", "drops@elixirdrops.net"}

  @doc """
  Builds the double-opt-in confirmation email for a newsletter subscriber.
  """
  @spec confirmation_email(text(), text()) :: email()
  def confirmation_email(recipient_email, confirm_url)
      when is_binary(recipient_email) and is_binary(confirm_url) do
    new()
    |> to(recipient_email)
    |> from(@sender)
    |> subject(@confirm_subject)
    |> text_body(
      "Click the link below to confirm your weekly ElixirDrops digest subscription: #{confirm_url}"
    )
  end

  @doc """
  Builds an isolated weekly digest email for a single active newsletter subscriber.
  """
  @spec weekly_digest_email(text(), [drop()], text(), drop_url_fun()) :: email()
  def weekly_digest_email(recipient_email, drops, unsubscribe_url, drop_url_fun)
      when is_binary(recipient_email) and is_list(drops) and is_binary(unsubscribe_url) and
             is_function(drop_url_fun, 1) do
    body = build_digest_body(drops, unsubscribe_url, drop_url_fun)

    new()
    |> to(recipient_email)
    |> from(@sender)
    |> subject(@digest_subject)
    |> header("List-Unsubscribe", "<#{unsubscribe_url}>")
    |> text_body(body)
  end

  defp build_digest_body(drops, unsubscribe_url, drop_url_fun) do
    drop_lines =
      Enum.map_join(drops, "\n", fn %Drop{short_id: short_id, title: title} ->
        "- #{title}: #{drop_url_fun.(short_id)}"
      end)

    String.trim_trailing("""
    #{@digest_intro}

    #{drop_lines}

    Unsubscribe: #{unsubscribe_url}
    """)
  end
end
