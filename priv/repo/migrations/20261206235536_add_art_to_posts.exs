defmodule Blog.Repo.Migrations.AddArtToPosts do
  use Ecto.Migration

  def change do
    # The name of an ascii.rest text piece to play on the post, or nil.
    alter table(:posts) do
      add :art, :string
    end
  end
end
