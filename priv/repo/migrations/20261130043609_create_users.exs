defmodule Blog.Repo.Migrations.CreateUsers do
  use Ecto.Migration

  def change do
    # Users are provisioned in Authentik and created here on first sign-in.
    create table(:users) do
      # The OpenID Connect subject: Authentik's stable id for the user.
      add :sub, :text, null: false
      add :username, :text, null: false
      # The username trimmed and lowercased, so names that differ only in case
      # or spacing count as the same name. SQLite's lower() only folds ASCII,
      # so this is computed in Elixir rather than by an index expression.
      add :username_key, :text, null: false
      add :name, :text
      add :email, :text
      add :admin, :boolean, null: false, default: false

      timestamps()
    end

    create unique_index(:users, [:sub])
    create unique_index(:users, [:username_key])
  end
end
