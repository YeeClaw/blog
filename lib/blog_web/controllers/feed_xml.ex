defmodule BlogWeb.FeedXML do
  @moduledoc """
  Builds the sitemap and the Atom feed as XML strings.

  These are built by hand rather than from templates: Phoenix escapes only
  HTML templates, and every value here (titles, URLs, rendered post HTML) must
  be XML-escaped explicitly.
  """

  @doc """
  A sitemap listing `entries`, each a map with `:loc` and an optional
  `:lastmod` date.
  """
  @spec sitemap([%{required(:loc) => String.t(), optional(:lastmod) => Date.t()}]) :: String.t()
  def sitemap(entries) do
    urls =
      Enum.map_join(entries, "\n", fn entry ->
        lastmod =
          case entry[:lastmod] do
            nil -> ""
            date -> "<lastmod>#{Date.to_iso8601(date)}</lastmod>"
          end

        "  <url><loc>#{escape(entry.loc)}</loc>#{lastmod}</url>"
      end)

    """
    <?xml version="1.0" encoding="UTF-8"?>
    <urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
    #{urls}
    </urlset>
    """
  end

  @doc """
  An Atom feed. `feed` needs `:title`, `:home_url`, `:self_url` and `:updated`;
  each entry needs `:title`, `:url`, `:published`, `:updated`, `:summary` and
  `:content_html`. Timestamps are ISO 8601 strings.
  """
  @spec atom(map(), [map()]) :: String.t()
  def atom(feed, entries) do
    items = Enum.map_join(entries, "\n", &atom_entry/1)

    """
    <?xml version="1.0" encoding="UTF-8"?>
    <feed xmlns="http://www.w3.org/2005/Atom">
      <title>#{escape(feed.title)}</title>
      <id>#{escape(feed.home_url)}</id>
      <link rel="alternate" type="text/html" href="#{escape(feed.home_url)}"/>
      <link rel="self" type="application/atom+xml" href="#{escape(feed.self_url)}"/>
      <updated>#{feed.updated}</updated>
      <author><name>#{escape(feed.title)}</name></author>
    #{items}
    </feed>
    """
  end

  defp atom_entry(entry) do
    """
      <entry>
        <title>#{escape(entry.title)}</title>
        <id>#{escape(entry.url)}</id>
        <link rel="alternate" type="text/html" href="#{escape(entry.url)}"/>
        <published>#{entry.published}</published>
        <updated>#{entry.updated}</updated>
        <summary>#{escape(entry.summary)}</summary>
        <content type="html">#{escape(entry.content_html)}</content>
      </entry>\
    """
  end

  @doc """
  Escapes the five characters XML reserves.
  """
  @spec escape(String.t()) :: String.t()
  def escape(text) do
    text
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
    |> String.replace("\"", "&quot;")
    |> String.replace("'", "&apos;")
  end
end
