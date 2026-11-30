defmodule Blog.AccountsTest do
  # Changes application env in one test, so not async.
  use Blog.DataCase, async: false

  alias Blog.Accounts

  defp claims(attrs) do
    Map.merge(%{"sub" => "abc-123", "preferred_username" => "austin", "groups" => []}, attrs)
  end

  describe "sign_in_from_claims/2" do
    test "creates a user on first sign-in" do
      assert {:ok, user} =
               Accounts.sign_in_from_claims(
                 claims(%{"name" => "Austin", "email" => "a@example.com"}),
                 "admins"
               )

      assert user.username == "austin"
      assert user.name == "Austin"
      refute user.admin
    end

    test "updates the same user by sub, including admin rights" do
      {:ok, user} = Accounts.sign_in_from_claims(claims(%{"groups" => ["admins"]}), "admins")
      assert user.admin

      {:ok, again} =
        Accounts.sign_in_from_claims(
          claims(%{"preferred_username" => "colt", "groups" => []}),
          "admins"
        )

      assert again.id == user.id
      assert again.username == "colt"
      refute again.admin
    end

    test "refuses claims without a username" do
      assert {:error, changeset} =
               Accounts.sign_in_from_claims(claims(%{"preferred_username" => nil}), "admins")

      assert "can't be blank" in errors_on(changeset).username
    end

    test "refuses a username another account has, whatever the case" do
      {:ok, _} = Accounts.sign_in_from_claims(claims(%{}), "admins")

      assert {:error, changeset} =
               Accounts.sign_in_from_claims(
                 claims(%{"sub" => "other", "preferred_username" => "AUSTIN"}),
                 "admins"
               )

      assert "has already been taken" in errors_on(changeset).username
    end
  end

  describe "name_reserved?/1" do
    test "covers registered usernames, ignoring case and spaces" do
      {:ok, _} = Accounts.sign_in_from_claims(claims(%{}), "admins")

      assert Accounts.name_reserved?("austin")
      assert Accounts.name_reserved?(" Austin ")
      refute Accounts.name_reserved?("austin2")
    end

    test "covers configured names before anyone signs in" do
      Application.put_env(:blog, :reserved_usernames, ["Colt"])
      on_exit(fn -> Application.delete_env(:blog, :reserved_usernames) end)

      assert Accounts.name_reserved?("colt")
      refute Accounts.name_reserved?("ada")
    end
  end
end
