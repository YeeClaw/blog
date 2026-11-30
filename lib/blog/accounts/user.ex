defmodule Blog.Accounts.User do
  @moduledoc """
  Someone with a coltco account. Accounts are provisioned in Authentik; a
  local user is created on first sign-in and refreshed on every one after, so
  Authentik stays the source of truth for names and admin rights.
  """
  use Ecto.Schema
  import Ecto.Changeset

  @type t :: %__MODULE__{
          id: integer() | nil,
          sub: String.t() | nil,
          username: String.t() | nil,
          username_key: String.t() | nil,
          name: String.t() | nil,
          email: String.t() | nil,
          admin: boolean(),
          inserted_at: NaiveDateTime.t() | nil,
          updated_at: NaiveDateTime.t() | nil
        }

  schema "users" do
    field :sub, :string
    field :username, :string
    field :username_key, :string
    field :name, :string
    field :email, :string
    field :admin, :boolean, default: false

    timestamps()
  end

  @doc """
  A changeset from identity-provider claims. Every field comes from Authentik,
  never from a form, so all of them are cast here.
  """
  @spec claims_changeset(t(), map()) :: Ecto.Changeset.t()
  def claims_changeset(%__MODULE__{} = user, attrs) do
    user
    |> cast(attrs, [:sub, :username, :name, :email, :admin])
    |> update_change(:username, &String.trim/1)
    |> validate_required([:sub, :username])
    |> validate_length(:username, max: 50)
    |> put_username_key()
    |> unique_constraint(:sub)
    |> unique_constraint(:username, name: :users_username_key_index)
  end

  defp put_username_key(changeset) do
    case get_field(changeset, :username) do
      nil -> changeset
      username -> put_change(changeset, :username_key, username_key(username))
    end
  end

  @doc """
  The form of a name used to compare names: trimmed and lowercased, so
  "Austin" and " austin" are the same name.
  """
  @spec username_key(String.t()) :: String.t()
  def username_key(name), do: name |> String.trim() |> String.downcase()
end
