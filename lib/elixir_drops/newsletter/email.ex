defmodule ElixirDrops.Newsletter.Email do
  @moduledoc """
  Email builders for newsletter double-opt-in confirmation.
  """

  import Swoosh.Email

  @type email :: Swoosh.Email.t()
  @type text :: String.t()

  @confirm_subject "Confirm your ElixirDrops weekly digest"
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
end
