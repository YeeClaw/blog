defmodule Blog.Accounts do
  @moduledoc """
  coltco accounts. There is no registration here: users exist in Authentik
  and arrive through OpenID Connect sign-in (see `BlogWeb.AuthController`).
  """
  import Ecto.Query

  alias Blog.Accounts.User
  alias Blog.Repo

  @spec get_user(integer()) :: User.t() | nil
  def get_user(id), do: Repo.get(User, id)

  @doc """
  Creates or updates the user described by OpenID Connect `claims`, matched
  on their `sub`. Admin rights come from membership of `admin_group` in the
  `groups` claim, and are re-read on every sign-in, so removing someone from
  the group in Authentik takes their rights away at their next sign-in.
  """
  @spec sign_in_from_claims(map(), String.t()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t()}
  def sign_in_from_claims(%{"sub" => sub} = claims, admin_group) when is_binary(sub) do
    attrs = %{
      sub: sub,
      username: claims["preferred_username"],
      name: claims["name"],
      email: claims["email"],
      admin: admin_group in List.wrap(claims["groups"])
    }

    (Repo.get_by(User, sub: sub) || %User{})
    |> User.claims_changeset(attrs)
    |> Repo.insert_or_update()
  end

  @doc """
  Whether anonymous commenters are barred from `name`: it belongs to a
  registered user, or is in the `:reserved_usernames` config, compared
  without regard to case or surrounding spaces.
  """
  @spec name_reserved?(String.t()) :: boolean()
  def name_reserved?(name) when is_binary(name) do
    key = User.username_key(name)

    reserved = Application.get_env(:blog, :reserved_usernames, [])

    key in Enum.map(reserved, &User.username_key/1) or
      Repo.exists?(from u in User, where: u.username_key == ^key)
  end
end
