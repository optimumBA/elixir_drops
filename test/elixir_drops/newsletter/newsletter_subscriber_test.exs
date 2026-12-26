defmodule ElixirDrops.Newsletter.NewsletterSubscriberTest do
  use ElixirDrops.DataCase, async: true

  alias ElixirDrops.Newsletter.NewsletterSubscriber
  alias ElixirDrops.Repo

  describe "changeset/2" do
    test "normalizes email by trimming whitespace and lowercasing and defaults status to pending" do
      changeset =
        NewsletterSubscriber.changeset(%NewsletterSubscriber{}, %{
          email: "  Alice.Example@ElixirDrops.NET  "
        })

      assert changeset.valid?
      assert get_change(changeset, :email) == "alice.example@elixirdrops.net"
      assert get_field(changeset, :status) == "pending"
    end

    test "rejects invalid emails and invalid statuses" do
      invalid_email =
        NewsletterSubscriber.changeset(%NewsletterSubscriber{}, %{
          email: "not-an-email"
        })

      refute invalid_email.valid?
      assert %{email: [_message]} = errors_on(invalid_email)

      invalid_status =
        NewsletterSubscriber.changeset(%NewsletterSubscriber{}, %{
          email: "valid@example.com",
          status: "unknown"
        })

      refute invalid_status.valid?
      assert %{status: [_message]} = errors_on(invalid_status)
    end

    test "enforces unique lowercased email index" do
      email = "unique-#{System.unique_integer([:positive])}@example.com"

      assert {:ok, _subscriber} =
               %NewsletterSubscriber{}
               |> NewsletterSubscriber.changeset(%{email: email})
               |> Repo.insert()

      assert {:error, changeset} =
               %NewsletterSubscriber{}
               |> NewsletterSubscriber.changeset(%{email: "  #{String.upcase(email)}  "})
               |> Repo.insert()

      assert %{email: ["has already been taken"]} = errors_on(changeset)
    end
  end

  describe "normalize_email/1" do
    test "trims and lowercases binary emails and returns nil for non-binaries" do
      assert NewsletterSubscriber.normalize_email("  USER@Example.COM ") == "user@example.com"
      assert is_nil(NewsletterSubscriber.normalize_email(nil))
      assert is_nil(NewsletterSubscriber.normalize_email(123))
    end
  end
end
