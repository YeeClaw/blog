# Blog

A technical blog built with [Phoenix](https://www.phoenixframework.org/) 1.8 and [LiveView](https://hexdocs.pm/phoenix_live_view) 1.1, backed by SQLite and styled with Tailwind CSS v4.

This is a learning project -- each feature is built incrementally to explore Phoenix and Elixir patterns from the ground up.

## Stack

- **Elixir** + **Phoenix 1.8**
- **Phoenix LiveView 1.1** for real-time, server-rendered UI
- **SQLite** via Ecto for persistence
- **Tailwind CSS v4** for styling

## Getting Started

```sh
mix setup        # install deps, create db, run migrations
mix phx.server   # start the dev server at localhost:4000
```

Or run inside IEx for interactive debugging:

```sh
iex -S mix phx.server
```

To try admin pages locally without Authentik, open
`/dev/sign-in-as/<name>?admin=true`. That route only exists in development.

## Deploying

The blog ships as a container: a Phoenix release on Debian, with the SQLite
database on a volume at `/var/lib/blog`. Migrations run when the container starts.

```sh
cp deploy/blog.env.example deploy/blog.env   # fill it in; it's git-ignored
docker compose -f deploy/compose.yaml up -d --build
```

The example Compose file publishes port 4000 on `127.0.0.1` only, for a
reverse proxy on the same host to terminate TLS in front of it. Behind a
proxy, keep `CLIENT_IP_HEADER` set so rate limits see each reader's address.
Sign-in goes through Authentik over OpenID Connect; `deploy/blog.env.example`
lists the settings, and the provider to create in Authentik.

Back up the database by copying it out of the volume while the blog runs:

```sh
docker compose -f deploy/compose.yaml exec blog \
  sqlite3 /var/lib/blog/blog.db ".backup /var/lib/blog/backup.db"
```

## Project Structure

```
lib/
  blog/            # Business logic (contexts, schemas)
    posts/         # Post schema and changesets
    posts.ex       # Posts context (CRUD operations)
  blog_web/        # Web layer
    components/    # UI components and layouts
    controllers/   # Traditional controller-based pages
    router.ex      # Route definitions
```

## Repository

Hosted on Forgejo at [forge.coltco.net/austin/blog](https://forge.coltco.net/austin/blog).
