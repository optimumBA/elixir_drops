defmodule ElixirDrops.AccountsTest do
  use ElixirDrops.DataCase, async: true

  import ElixirDrops.AccountsFixtures

  alias ElixirDrops.Accounts
  alias ElixirDrops.Accounts.User
  alias ElixirDrops.Accounts.UserToken

  @valid_attrs %{
    avatar: "https://avatars.githubusercontent.com/u/1456872?v=4",
    email: "some_email@gmail.com",
    github_username: "github_username",
    github_id: 1_456_872,
    name: "user"
  }
  @invalid_attrs %{
    avatar: nil,
    email: "my_emailgmail.com",
    github_username: nil,
    github_id: 0
  }

  defp create_user_and_token(_attrs) do
    user = user_fixture()
    token = Accounts.generate_user_session_token(user)
    %{user: user, token: token}
  end

  describe "change_user/1" do
    test "returns a user changeset" do
      assert %Ecto.Changeset{} = Accounts.change_user(%User{}, @valid_attrs)
    end

    test "returns a valid changeset" do
      changeset = Accounts.change_user(%User{}, @valid_attrs)
      assert changeset.valid?
    end

    test "returns an invalid changeset" do
      changeset = Accounts.change_user(%User{}, @invalid_attrs)
      refute changeset.valid?
    end
  end

  describe "register_user/1" do
    test "with valid data creates a user" do
      {:ok, %User{} = user} = Accounts.register_user(@valid_attrs)

      assert user.avatar == "https://avatars.githubusercontent.com/u/1456872?v=4"
      assert user.email == "some_email@gmail.com"
      assert user.github_username == "github_username"
      assert user.github_id == 1_456_872
    end

    test "with invalid data returns error changeset" do
      assert {:error, %Ecto.Changeset{}} = Accounts.register_user(@invalid_attrs)
    end

    test "assigns a Drop-format short id that updates preserve" do
      user = user_fixture()

      assert user.short_id =~ ~r/\A[A-HJ-NP-RT-Za-km-z1-46-9]{8}\z/

      {:ok, updated} = Accounts.update_user(user, %{name: "Renamed", short_id: "AAAAAAAA"})
      assert updated.name == "Renamed"
      assert updated.short_id == user.short_id
    end

    test "retries when the generated short id collides with an existing user" do
      seed = {101, 202, 303}
      :rand.seed(:exsss, seed)
      first = user_fixture()

      :rand.seed(:exsss, seed)
      second = user_fixture()

      assert second.short_id =~ ~r/\A[A-HJ-NP-RT-Za-km-z1-46-9]{8}\z/
      assert second.short_id != first.short_id
    end

    test "validates github_id uniqueness" do
      # Create a user with a specific github_id
      user = user_fixture(%{github_id: 1_456_872})

      new_user = %{
        avatar: "https://avatars.githubusercontent.com/u/#{user.github_id}?v=4",
        email: "new@gmail.com",
        github_id: user.github_id,
        github_username: "new_username",
        name: "username"
      }

      {:error, changeset} = Accounts.register_user(new_user)
      assert "has already been taken" in errors_on(changeset).github_id
    end
  end

  describe "generate_user_session_token/1" do
    @describetag error_path_exemption:
                   "For a persisted user token generation returns a token; validation is performed when the session is read."

    setup [:create_user_and_token]

    test "generates a token", %{user: user} do
      token = Accounts.generate_user_session_token(user)
      assert user_token = Repo.get_by(UserToken, token: token)
      assert user_token.context == "session"
    end

    test "sets a github session token", %{user: user} do
      token = Accounts.generate_user_session_token(user)
      assert user_token = Repo.get_by(UserToken, token: token)
      assert user_token.context == "session"
    end
  end

  describe "verify_session_token_query/1" do
    setup [:create_user_and_token]

    test "verifies some query", %{user: user} do
      token = Accounts.generate_user_session_token(user)
      assert UserToken.verify_session_token_query(token)
    end
  end

  describe "build_session_token/1" do
    setup [:create_user_and_token]

    test "returns github token", %{user: user} do
      {_token, %{token: token, context: context, user_id: user_id}} =
        UserToken.build_session_token(user)

      assert user_id == user.id
      assert context == "session"

      assert {:ok, _query} = UserToken.verify_session_token_query(token)
    end
  end

  describe "get_user_by_session_token/1" do
    setup [:create_user_and_token]

    test "returns user by token", %{user: user, token: token} do
      assert session_user = Accounts.get_user_by_session_token(token)
      assert session_user.id == user.id
    end

    test "doesn't return user for invalid token" do
      refute Accounts.get_user_by_session_token("oops")
    end

    test "doesn't return user when token in nil" do
      refute Accounts.get_user_by_session_token(nil)
    end

    test "doesn't return user for expired token", %{token: token} do
      expired_at = NaiveDateTime.add(NaiveDateTime.utc_now(), -366 * 24 * 60 * 60, :second)
      {1, nil} = Repo.update_all(UserToken, set: [inserted_at: expired_at])
      refute Accounts.get_user_by_session_token(token)
    end
  end

  describe "get_user_by_github_session_token/2" do
    setup [:create_user_and_token]

    test "returns user by token", %{user: user, token: token} do
      assert session_user = Accounts.get_user_by_session_token(token)
      assert session_user.id == user.id
    end

    test "doesn't return user for invalid token" do
      refute Accounts.get_user_by_session_token("oops")
    end

    test "doesn't return user for expired token", %{token: token} do
      expired_at = NaiveDateTime.add(NaiveDateTime.utc_now(), -366 * 24 * 60 * 60, :second)
      {1, nil} = Repo.update_all(UserToken, set: [inserted_at: expired_at])
      refute Accounts.get_user_by_session_token(token)
    end
  end

  describe "delete_user_session_token/1" do
    @describetag error_path_exemption: "Deleting a session token is idempotent and returns :ok."

    setup [:create_user_and_token]

    test "deletes the token", %{user: user} do
      token = Accounts.generate_user_session_token(user)
      assert Accounts.delete_user_session_token(token) == :ok
      refute Accounts.get_user_by_session_token(token)
    end

    test "deletes all tokens for the given user", %{user: user} do
      token = Accounts.generate_user_session_token(user)

      assert Accounts.clear_all_tokens_for_user(user) == :ok
      assert is_nil(Accounts.get_user_by_session_token(token))
    end
  end

  describe "get_user!/1" do
    setup [:create_user_and_token]

    test "returns the user with given id", %{user: user} do
      assert Accounts.get_user!(user.id) == user
    end

    test "raises NoResultsError exception if user doesn't exist" do
      assert_raise Ecto.NoResultsError, fn ->
        Accounts.get_user!("14444444-edaa-444a-a333-7a77758ad305")
      end
    end
  end

  describe "get_user_by_github_id/1" do
    setup [:create_user_and_token]

    test "returns the user with given github_username", %{user: user} do
      {:ok, returned_user} = Accounts.get_user_by_github_id(user.github_id)
      assert user == returned_user
    end

    test "returns error if user doesn't exist", %{user: _user} do
      {:error, reason} = Accounts.get_user_by_github_id(4444)
      assert reason == "User not found!"
    end
  end

  describe "get_or_create_user/1" do
    setup [:create_user_and_token]

    test "returns an error when a new user has invalid attributes" do
      assert {:error, changeset} = Accounts.get_or_create_user(%{github_id: 98_765_432})
      assert "can't be blank" in errors_on(changeset).github_username
    end

    test "creates new user with valid params" do
      {:ok, returned_user} =
        Accounts.get_or_create_user(%{
          avatar: "https://avatars.githubusercontent.com/u/12345678?v=4",
          email: "user@email.com",
          github_username: "gt_username",
          github_id: 12_345_678,
          name: "username"
        })

      assert returned_user.avatar == "https://avatars.githubusercontent.com/u/12345678?v=4"
      assert returned_user.email == "user@email.com"
      assert returned_user.github_username == "gt_username"
      assert returned_user.github_id == 12_345_678
    end

    test "returns user if user already exists", %{user: user_1} do
      # Use the same github_id as the existing user to test that it returns the existing one
      user_attrs = %{
        avatar: "https://avatars.githubusercontent.com/u/different?v=4",
        email: "different@gmail.com",
        github_username: "different_username",
        github_id: user_1.github_id,
        name: "different_name"
      }

      {:ok, user_2} = Accounts.get_or_create_user(user_attrs)

      # Should return the existing user, not create a new one
      assert user_1.id == user_2.id
      assert user_1.email == user_2.email
      assert user_1.github_username == user_2.github_username
      assert user_1.github_id == user_2.github_id
    end
  end

  describe "get_public_user/1" do
    test "returns the user for a short id" do
      user = user_fixture()

      assert Accounts.get_public_user(user.short_id).id == user.id
    end

    test "returns nil for a UUID, an unknown short id and malformed input" do
      user = user_fixture()

      assert is_nil(Accounts.get_public_user(user.id))
      assert is_nil(Accounts.get_public_user("ZZZZZZZZ"))
      assert is_nil(Accounts.get_public_user("IIIIIIII"))
      assert is_nil(Accounts.get_public_user("DgH3ELi"))
      assert is_nil(Accounts.get_public_user("bad id"))
      assert is_nil(Accounts.get_public_user(nil))
    end
  end

  describe "update_user/2" do
    setup [:create_user_and_token]

    test "with valid data updates the user", %{user: user} do
      update_attrs = %{
        email: "some_updated_email@gmail.com",
        github_username: "updated_github_username"
      }

      assert {:ok, %User{} = user} = Accounts.update_user(user, update_attrs)
      assert user.email == "some_updated_email@gmail.com"
      assert user.github_username == "updated_github_username"
    end

    test "with invalid data returns error changeset", %{user: user} do
      assert {:error, %Ecto.Changeset{}} = Accounts.update_user(user, @invalid_attrs)
      assert user == Accounts.get_user!(user.id)
    end
  end
end
