defmodule BlogWeb.FeedController do
  @moduledoc """
  Serves the files crawlers and feed readers ask for: robots.txt, the sitemap
  and the feeds, in Atom (/feed.xml) and RSS 2.0 (/rss.xml). Only published
  posts appear in them.
  """
  use BlogWeb, :controller

  alias Blog.Markdown
  alias Blog.Posts
  alias BlogWeb.FeedXML
  alias BlogWeb.PostHTML

  @feed_title "coltco"
  @feed_description "Posts from coltco."
  @feed_size 20

  # Served dynamically so the Sitemap line carries the deployed host.
  def robots(conn, _params) do
    body = """
    User-agent: *
    Disallow: /posts/new
    Disallow: /posts/*/edit

    Sitemap: #{url(~p"/sitemap.xml")}
    """

    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(200, body)
  end

  def sitemap(conn, _params) do
    posts = Posts.list_published_posts()

    pages = [
      %{loc: url(~p"/"), lastmod: latest_date(posts)},
      %{loc: url(~p"/about")}
    ]

    entries =
      pages ++
        Enum.map(posts, fn post ->
          %{loc: url(~p"/posts/#{post.slug}"), lastmod: NaiveDateTime.to_date(post.updated_at)}
        end)

    conn
    |> put_resp_content_type("application/xml")
    |> send_resp(200, FeedXML.sitemap(entries))
  end

  def atom(conn, _params) do
    posts = Enum.take(Posts.list_published_posts(), @feed_size)

    feed = %{
      title: @feed_title,
      home_url: url(~p"/"),
      self_url: url(~p"/feed.xml"),
      updated: feed_updated(posts)
    }

    entries =
      Enum.map(posts, fn post ->
        %{
          title: post.title,
          url: url(~p"/posts/#{post.slug}"),
          published: DateTime.to_iso8601(post.published_at),
          updated: naive_utc_iso8601(post.updated_at),
          summary: PostHTML.excerpt(post.body),
          content_html: Markdown.to_html(post.body)
        }
      end)

    conn
    |> put_resp_content_type("application/atom+xml")
    |> send_resp(200, FeedXML.atom(feed, entries))
  end

  def rss(conn, _params) do
    posts = Enum.take(Posts.list_published_posts(), @feed_size)

    feed = %{
      title: @feed_title,
      description: @feed_description,
      home_url: url(~p"/"),
      self_url: url(~p"/rss.xml"),
      updated:
        if(posts != [],
          do: posts |> Enum.map(& &1.updated_at) |> Enum.max(NaiveDateTime) |> FeedXML.rfc822()
        )
    }

    items =
      Enum.map(posts, fn post ->
        %{
          title: post.title,
          url: url(~p"/posts/#{post.slug}"),
          published: FeedXML.rfc822(post.published_at),
          content_html: Markdown.to_html(post.body)
        }
      end)

    conn
    |> put_resp_content_type("application/rss+xml")
    |> send_resp(200, FeedXML.rss(feed, items))
  end

  defp latest_date([]), do: nil

  defp latest_date(posts),
    do: posts |> Enum.map(& &1.updated_at) |> Enum.max(NaiveDateTime) |> NaiveDateTime.to_date()

  # Atom requires <updated> even on an empty feed; the epoch is a stable stand-in.
  defp feed_updated([]), do: "1970-01-01T00:00:00Z"

  defp feed_updated(posts) do
    posts |> Enum.map(& &1.updated_at) |> Enum.max(NaiveDateTime) |> naive_utc_iso8601()
  end

  # Ecto's timestamps are naive datetimes stored in UTC.
  defp naive_utc_iso8601(naive),
    do: naive |> NaiveDateTime.truncate(:second) |> NaiveDateTime.to_iso8601() |> Kernel.<>("Z")
end
