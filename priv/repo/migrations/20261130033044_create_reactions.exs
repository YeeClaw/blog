defmodule Blog.Repo.Migrations.CreateReactions do
  use Ecto.Migration

  def change do
    # Every reaction belongs to a post, so one query loads a whole discussion's
    # reactions. A reaction with a comment_id is on that comment; one without is
    # on the post itself.
    create table(:reactions) do
      add :post_id, references(:posts, on_delete: :delete_all), null: false
      add :comment_id, references(:comments, on_delete: :delete_all)
      add :reactor_id, :text, null: false
      add :kind, :text, null: false

      timestamps(updated_at: false)
    end

    # SQLite treats NULLs as distinct in unique indexes, so post reactions
    # (comment_id NULL) need their own partial index.
    create unique_index(:reactions, [:comment_id, :reactor_id, :kind],
             where: "comment_id IS NOT NULL",
             name: :reactions_comment_reactor_kind_index
           )

    create unique_index(:reactions, [:post_id, :reactor_id, :kind],
             where: "comment_id IS NULL",
             name: :reactions_post_reactor_kind_index
           )
  end
end
