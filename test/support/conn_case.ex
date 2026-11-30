defmodule BlogWeb.ConnCase do
  @moduledoc """
  This module defines the test case to be used by
  tests that require setting up a connection.

  Such tests rely on `Phoenix.ConnTest` and also
  import other functionality to make it easier
  to build common data structures and query the data layer.

  Finally, if the test case interacts with the database,
  we enable the SQL sandbox, so changes done to the database
  are reverted at the end of every test. If you are using
  PostgreSQL, you can even run database tests asynchronously
  by setting `use BlogWeb.ConnCase, async: true`, although
  this option is not recommended for other databases.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      # The default endpoint for testing
      @endpoint BlogWeb.Endpoint

      use BlogWeb, :verified_routes

      # Import conveniences for testing with connections
      import Plug.Conn
      import Phoenix.ConnTest
      import BlogWeb.ConnCase
    end
  end

  @doc """
  Creates a user as a sign-in from Authentik would. Pass `admin: true` for
  an admin.
  """
  def user_fixture(attrs \\ %{}) do
    attrs = Map.new(attrs)
    username = Map.get(attrs, :username, "user#{System.unique_integer([:positive])}")
    groups = if Map.get(attrs, :admin, false), do: ["admins"], else: []

    {:ok, user} =
      Blog.Accounts.sign_in_from_claims(
        %{"sub" => "test:" <> username, "preferred_username" => username, "groups" => groups},
        "admins"
      )

    user
  end

  @doc "Signs `user` in on `conn`, as the sign-in callback would."
  def sign_in(conn, user) do
    conn
    |> Phoenix.ConnTest.init_test_session(%{})
    |> BlogWeb.UserAuth.sign_in(user)
  end

  @doc "Setup: signs in a new admin. Use with `setup :sign_in_admin`."
  def sign_in_admin(%{conn: conn}) do
    admin = user_fixture(admin: true)
    %{conn: sign_in(conn, admin), admin: admin}
  end

  setup tags do
    Blog.DataCase.setup_sandbox(tags)
    {:ok, conn: Phoenix.ConnTest.build_conn()}
  end
end
