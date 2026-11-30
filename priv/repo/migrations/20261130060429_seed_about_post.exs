defmodule Blog.Repo.Migrations.SeedAboutPost do
  use Ecto.Migration

  # The special .about post behind /about, as an empty draft, so the admin's
  # edit link on /about has something to open. /about keeps its placeholder
  # until this is written and published. SQL rather than the schema, so this
  # migration doesn't change when the Post module does.
  def up do
    execute """
    INSERT INTO posts (slug, title, body, published_at, inserted_at, updated_at)
    SELECT '.about', 'about', '', NULL,
           strftime('%Y-%m-%dT%H:%M:%S', 'now'), strftime('%Y-%m-%dT%H:%M:%S', 'now')
    WHERE NOT EXISTS (SELECT 1 FROM posts WHERE slug = '.about')
    """
  end

  def down do
    execute "DELETE FROM posts WHERE slug = '.about'"
  end
end
