defmodule Blog.Repo.Migrations.AddUserToComments do
  use Ecto.Migration

  def change do
    # Set for comments by signed-in users. Removing a user keeps their
    # comments, which then read as anonymous.
    alter table(:comments) do
      add :user_id, references(:users, on_delete: :nilify_all)
    end

    create index(:comments, [:user_id])
  end
end
