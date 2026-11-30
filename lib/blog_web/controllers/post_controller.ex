defmodule BlogWeb.PostController do
  use BlogWeb, :controller

  alias Blog.Markdown
  alias Blog.Posts
  alias BlogWeb.PostHTML

  def show(conn, %{"slug" => slug}) do
    # Drafts 404 for everyone but an admin previewing them.
    post =
      Posts.get_post_by_slug!(slug, drafts?: BlogWeb.UserAuth.admin?(conn.assigns.current_user))

    canonical_url = url(~p"/posts/#{post.slug}")
    description = PostHTML.excerpt(post.body)

    render(
      conn,
      :show,
      post: post,
      body_html: Markdown.to_html(post.body),
      reading_minutes: PostHTML.reading_minutes(post.body),
      page_title: post.title,
      meta_description: description,
      canonical_url: canonical_url,
      og_type: "article",
      nav: :posts,
      json_ld: json_ld(post, canonical_url, description)
    )
  end

  # schema.org BlogPosting: lets search engines read the headline and dates.
  defp json_ld(post, canonical_url, description) do
    %{
      "@context" => "https://schema.org",
      "@type" => "BlogPosting",
      "headline" => post.title,
      "description" => description,
      "url" => canonical_url,
      "mainEntityOfPage" => canonical_url,
      "dateModified" => NaiveDateTime.to_iso8601(post.updated_at)
    }
    |> maybe_put("datePublished", post.published_at && DateTime.to_iso8601(post.published_at))
  end

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)
end
