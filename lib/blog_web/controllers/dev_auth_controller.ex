defmodule BlogWeb.DevAuthController do
  @moduledoc """
  Development only: signs in as any username without Authentik, through the
  same `Blog.Accounts.sign_in_from_claims/2` path a real sign-in takes.
  Routed only when `:dev_routes` is on, which it never is in production.

      /dev/sign-in-as/austin?admin=true
  """
  use BlogWeb, :controller

  alias Blog.Accounts
  alias BlogWeb.UserAuth

  @admin_group "dev-admins"

  def sign_in_as(conn, %{"username" => username} = params) do
    groups = if params["admin"] == "true", do: [@admin_group], else: []
    claims = %{"sub" => "dev:" <> username, "preferred_username" => username, "groups" => groups}

    {:ok, user} = Accounts.sign_in_from_claims(claims, @admin_group)

    conn
    |> UserAuth.sign_in(user)
    |> put_flash(:info, "signed in as #{user.username} (dev).")
    |> redirect(to: UserAuth.safe_return_to(params["return_to"]))
  end
end
