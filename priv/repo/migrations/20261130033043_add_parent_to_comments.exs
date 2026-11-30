defmodule Blog.Repo.Migrations.AddParentToComments do
  use Ecto.Migration

  def change do
    # Deleting a comment deletes its replies for now. Soft deletion, which would
    # keep replies under a "[deleted]" placeholder, replaces this later.
    alter table(:comments) do
      add :parent_id, references(:comments, on_delete: :delete_all)
    end

    create index(:comments, [:parent_id])
  end
end
