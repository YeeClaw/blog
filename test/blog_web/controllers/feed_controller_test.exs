defmodule BlogWeb.FeedControllerTest do
  use BlogWeb.ConnCase

  alias Blog.Posts

  setup do
    {:ok, published} =
      Posts.create_post(%{
        "title" => "Fish & <Chips>",
        "body" => "A **bold** first paragraph.",
        "published_at" => ~U[2026-02-08 12:00:00Z]
      })

    {:ok, older} =
      Posts.create_post(%{
        "title" => "Older Post",
        "body" => "Earlier.",
        "published_at" => ~U[2025-11-03 09:00:00Z]
      })

    {:ok, draft} = Posts.create_post(%{"title" => "Secret Draft", "body" => "Not yet."})

    {:ok, scheduled} =
      Posts.create_post(%{
        "title" => "Coming Soon",
        "body" => "Later.",
        "published_at" => ~U[2099-01-01 00:00:00Z]
      })

    %{published: published, older: older, draft: draft, scheduled: scheduled}
  end

  describe "GET /robots.txt" do
    test "keeps crawlers out of the editor and points at the sitemap", %{conn: conn} do
      conn = get(conn, ~p"/robots.txt")
      body = response(conn, 200)

      assert response_content_type(conn, :txt)
      assert body =~ "Disallow: /posts/new"
      assert body =~ "Disallow: /posts/*/edit"
      assert body =~ ~r{^Sitemap: https?://\S+/sitemap\.xml$}m
    end
  end

  describe "GET /sitemap.xml" do
    setup %{conn: conn} do
      conn = get(conn, ~p"/sitemap.xml")
      %{conn: conn, body: response(conn, 200)}
    end

    test "is XML", %{conn: conn} do
      assert [content_type] = get_resp_header(conn, "content-type")
      assert content_type =~ "application/xml"
    end

    test "lists the home page, the about page and published posts", %{body: body} = ctx do
      locs =
        Regex.scan(~r{<loc>([^<]+)</loc>}, body)
        |> Enum.map(fn [_, loc] -> URI.parse(loc).path end)

      assert locs == ["/", "/about", "/posts/#{ctx.published.slug}", "/posts/#{ctx.older.slug}"]
    end

    test "leaves drafts out", %{body: body, draft: draft} do
      refute body =~ draft.slug
    end
  end

  describe "GET /feed.xml" do
    setup %{conn: conn} do
      conn = get(conn, ~p"/feed.xml")
      %{conn: conn, body: response(conn, 200)}
    end

    test "is an Atom feed", %{conn: conn, body: body} do
      assert [content_type] = get_resp_header(conn, "content-type")
      assert content_type =~ "application/atom+xml"
      assert body =~ ~s(<feed xmlns="http://www.w3.org/2005/Atom">)
    end

    test "has published posts newest first, and no drafts", %{body: body, draft: draft} do
      titles =
        Regex.scan(~r{<entry>\s*<title>([^<]+)</title>}, body) |> Enum.map(fn [_, t] -> t end)

      assert titles == ["Fish &amp; &lt;Chips&gt;", "Older Post"]
      refute body =~ draft.title
    end

    test "escapes the rendered HTML inside <content>", %{body: body} do
      assert body =~ "&lt;strong&gt;bold&lt;/strong&gt;"
      refute body =~ "<strong>"
    end

    test "uses the post's publish date", %{body: body} do
      assert body =~ "<published>2026-02-08T12:00:00Z</published>"
    end

    # :xmerl ships with OTP but some distros package it separately.
    @tag skip: not Code.ensure_loaded?(:xmerl_scan) && "xmerl is not installed"
    test "parses as XML", %{body: body} do
      assert {:ok, _} = parse_xml(body)
    end
  end

  test "pages advertise the feed", %{conn: conn, published: post} do
    doc = conn |> get(~p"/posts/#{post.slug}") |> html_response(200) |> LazyHTML.from_document()

    assert doc
           |> LazyHTML.query("link[rel='alternate'][type='application/atom+xml']")
           |> LazyHTML.attribute("href") == ["/feed.xml"]
  end

  defp parse_xml(body) do
    {doc, _rest} = body |> String.to_charlist() |> :xmerl_scan.string(quiet: true)
    {:ok, doc}
  catch
    :exit, reason -> {:error, reason}
  end

  test "scheduled posts stay out of the feed and sitemap until their time", %{
    conn: conn,
    scheduled: scheduled
  } do
    refute conn |> get(~p"/feed.xml") |> response(200) =~ scheduled.slug
    refute build_conn() |> get(~p"/sitemap.xml") |> response(200) =~ scheduled.slug
  end
end
