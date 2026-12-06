defmodule Blog.Repo.Migrations.CreateTags do
  use Ecto.Migration

  def change do
    # A tag's name is already normalized (lowercase words joined by hyphens),
    # so it doubles as the label readers see and the ?tag= value in URLs.
    create table(:tags) do
      add :name, :string, null: false
    end

    create unique_index(:tags, [:name])

    # Deleting a post or a tag takes its links with it. A tag no post uses
    # anymore stays behind, harmless: the tag lists only count visible posts.
    create table(:posts_tags, primary_key: false) do
      add :post_id, references(:posts, on_delete: :delete_all), null: false
      add :tag_id, references(:tags, on_delete: :delete_all), null: false
    end

    create unique_index(:posts_tags, [:post_id, :tag_id])
    create index(:posts_tags, [:tag_id])
  end
end
