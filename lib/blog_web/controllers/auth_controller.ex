defmodule BlogWeb.AuthController do
  @moduledoc """
  Sign-in through Authentik with OpenID Connect's authorization code flow.

  `sign_in` sends the reader to Authentik; Authentik sends them back to
  `callback` with a code, which `Oidcc.Plug.AuthorizationCallback` exchanges
  for verified claims (checking state, nonce and PKCE on the way). The user
  is then created or refreshed from those claims. There is no registration:
  accounts are provisioned in Authentik.

  Configured from `OIDC_ISSUER`, `OIDC_CLIENT_ID`, `OIDC_CLIENT_SECRET` and
  `OIDC_ADMIN_GROUP` (see config/runtime.exs). In Authentik, give the
  provider the redirect URI `<site URL>/auth/callback` and the `openid`,
  `profile` and `email` scopes; `profile` carries the `groups` claim.
  """
  use BlogWeb, :controller

  require Logger

  alias Blog.Accounts
  alias BlogWeb.UserAuth

  plug :require_configured when action in [:sign_in, :callback]

  # Options are functions so they're read at runtime, from runtime.exs.
  plug Oidcc.Plug.Authorize,
       [
         provider: Blog.Authentik,
         client_id: &__MODULE__.client_id/0,
         client_secret: &__MODULE__.client_secret/0,
         redirect_uri: &__MODULE__.redirect_uri/0,
         scopes: ["openid", "profile", "email"]
       ]
       when action == :sign_in

  plug Oidcc.Plug.AuthorizationCallback,
       [
         provider: Blog.Authentik,
         client_id: &__MODULE__.client_id/0,
         client_secret: &__MODULE__.client_secret/0,
         redirect_uri: &__MODULE__.redirect_uri/0
       ]
       when action == :callback

  @doc false
  def client_id, do: config(:client_id)
  @doc false
  def client_secret, do: config(:client_secret)
  @doc false
  def redirect_uri, do: url(~p"/auth/callback")

  defp config(key), do: Application.get_env(:blog, :oidc, [])[key]

  # Oidcc.Plug.Authorize has already sent the redirect to Authentik.
  def sign_in(conn, _params), do: conn

  def callback(
        %{private: %{Oidcc.Plug.AuthorizationCallback => {:ok, {token, userinfo}}}} = conn,
        _params
      ) do
    claims = Map.merge(token.id.claims, userinfo || %{})
    return_to = UserAuth.safe_return_to(conn.private[Oidcc.Plug.Authorize.State])

    case Accounts.sign_in_from_claims(claims, config(:admin_group)) do
      {:ok, user} ->
        conn
        |> UserAuth.sign_in(user)
        |> put_flash(:info, "signed in as #{user.username}.")
        |> redirect(to: return_to)

      {:error, changeset} ->
        Logger.warning(
          "Sign-in refused for #{inspect(claims["sub"])}: #{inspect(changeset.errors)}"
        )

        conn
        |> put_flash(
          :error,
          "couldn't sign you in: your account is missing a username, or it clashes with another one."
        )
        |> redirect(to: return_to)
    end
  end

  def callback(
        %{private: %{Oidcc.Plug.AuthorizationCallback => {:error, reason}}} = conn,
        _params
      ) do
    Logger.warning("Sign-in callback failed: #{inspect(reason)}")

    conn
    |> put_flash(:error, "sign-in didn't complete. try again.")
    |> redirect(to: ~p"/")
  end

  # The header's signout/ link lands here: a page with a button that sends
  # the DELETE, since static pages can't send one themselves.
  def confirm_sign_out(conn, _params) do
    render(conn, :sign_out, page_title: "Sign out")
  end

  def sign_out(conn, _params) do
    conn
    |> UserAuth.sign_out()
    |> redirect(to: ~p"/")
  end

  defp require_configured(conn, _opts) do
    if config(:issuer) && client_id() && client_secret() do
      conn
    else
      conn
      |> put_flash(:error, "sign-in isn't set up on this site.")
      |> redirect(to: ~p"/")
      |> halt()
    end
  end
end
