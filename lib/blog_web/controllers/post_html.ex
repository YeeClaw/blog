defmodule BlogWeb.PostHTML do
  @moduledoc """
  Templates rendered by `BlogWeb.PostController`, and the small text helpers
  they need.
  """
  use BlogWeb, :html

  alias Blog.Markdown

  embed_templates "post_html/*"

  @doc """
  Everything the post page and its layout need, for `post` with its tags
  loaded. The controller renders with these, and `BlogWeb.PageBudget`
  renders the same page with them to measure it.
  """
  @spec page_assigns(Blog.Posts.Post.t()) :: keyword()
  def page_assigns(post) do
    canonical_url = url(~p"/posts/#{post.slug}")
    description = excerpt(post.body)

    [
      post: post,
      body_html: Markdown.to_html(post.body),
      reading_minutes: reading_minutes(post.body),
      art: Blog.Art.get(post.art),
      page_title: post.title,
      meta_description: description,
      canonical_url: canonical_url,
      og_type: "article",
      nav: :posts,
      json_ld: json_ld(post, canonical_url, description)
    ]
  end

  @words_per_minute 200
  @excerpt_length 155

  @doc """
  Whole minutes to read `body`, never less than one.
  """
  @spec reading_minutes(String.t()) :: pos_integer()
  def reading_minutes(body) do
    words = body |> String.split(~r/\s+/, trim: true) |> length()
    max(1, ceil(words / @words_per_minute))
  end

  @doc """
  A plain-text summary for the meta description: the first prose paragraph of
  the Markdown, with inline markup removed, cut at a word boundary.
  """
  @spec excerpt(String.t()) :: String.t()
  def excerpt(body) do
    body
    |> String.split(~r/\n\s*\n/, trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.find("", &prose?/1)
    |> String.replace(~r/!?\[([^\]]*)\]\([^)]*\)/, "\\1")
    |> String.replace(~r/[`*]|~~/, "")
    |> String.replace(~r/\s+/, " ")
    |> truncate()
  end

  # Headings, code fences, lists, quotes, tables and raw HTML are not prose.
  defp prose?(block), do: not String.match?(block, ~r/^(#|```|~~~|[-*+] |\d+\. |>|\||<)/)

  defp truncate(text) do
    if String.length(text) <= @excerpt_length, do: text, else: cut(text)
  end

  defp cut(text) do
    cut =
      text
      |> String.slice(0, @excerpt_length)
      |> String.replace(~r/\s+\S*$/, "")

    cut <> "…"
  end

  @doc """
  A post's date as shown on the page, e.g. `2025-12-14`, or `draft`.
  """
  @spec display_date(DateTime.t() | nil) :: String.t()
  def display_date(nil), do: "draft"
  def display_date(%DateTime{} = at), do: at |> DateTime.to_date() |> Date.to_iso8601()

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
