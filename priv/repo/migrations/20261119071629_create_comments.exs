defmodule Blog.Repo.Migrations.CreateDiscussions do
  use Ecto.Migration

  def change do
    create table(:comments) do
      add :post_id, references(:posts, on_delete: :delete_all), null: false
      add :author, :text, null: false
      add :body, :text, null: false

      timestamps()
    end

    create index(:comments, [:post_id])
  end
end
