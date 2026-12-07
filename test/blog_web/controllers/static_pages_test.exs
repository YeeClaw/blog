defmodule BlogWeb.StaticPagesTest do
  @moduledoc """
  The static pages promise one-round-trip rendering: no external stylesheet,
  and a response that fits the ~14kb TCP initial window. They load no
  JavaScript, except a post with ascii art, which loads one deferred module.
  """
  use BlogWeb.ConnCase

  alias Blog.Posts
  alias BlogWeb.Layouts

  # The first TCP round trip carries roughly 14kb (10 segments, RFC 6928).
  @first_round_trip_bytes 14_000
  # Inlined CSS is paid on every page, so it gets a budget of its own to leave
  # most of the window for the post itself.
  @inline_css_budget_bytes 3_000

  setup do
    {:ok, post} =
      Posts.create_post(%{
        "title" => "Pattern Matching Is Not Assignment",
        "body" => """
        In Elixir, `=` is the *match operator*, not assignment.

        ## Binding on the left

        ```elixir
        {:ok, post} = Blog.Posts.create_post(attrs)
        ```

        - The specific clause goes first.
        - The catch-all goes last.
        """,
        "published_at" => ~U[2025-12-14 18:30:00Z]
      })

    %{post: post}
  end

  for path <- [:post, :about] do
    describe "#{path} page" do
      setup %{conn: conn, post: post} do
        path = if unquote(path) == :post, do: ~p"/posts/#{post.slug}", else: ~p"/about"
        html = conn |> get(path) |> html_response(200)
        %{html: html, doc: LazyHTML.from_document(html)}
      end

      test "ships no JavaScript without art, and no external stylesheet", %{doc: doc} do
        assert doc |> LazyHTML.query("script:not([type='application/ld+json'])") |> Enum.empty?()
        assert doc |> LazyHTML.query("link[rel='stylesheet']") |> Enum.empty?()
      end

      test "inlines its CSS", %{doc: doc} do
        refute doc |> LazyHTML.query("head style") |> Enum.empty?()
      end

      test "fits in the first round trip", %{html: html} do
        assert byte_size(:zlib.gzip(html)) < @first_round_trip_bytes
      end
    end
  end

  describe "a post with ascii art" do
    setup %{conn: conn, post: post} do
      {:ok, post} = Posts.update_post(post, %{"art" => "donut"})
      html = conn |> get(~p"/posts/#{post.slug}") |> html_response(200)
      %{html: html, doc: LazyHTML.from_document(html)}
    end

    test "loads only art.js, as a module", %{doc: doc} do
      scripts = LazyHTML.query(doc, "script:not([type='application/ld+json'])")

      assert LazyHTML.attribute(scripts, "type") == ["module"]
      assert [src] = LazyHTML.attribute(scripts, "src")
      assert src =~ ~r{^/assets/js/art(-[0-9a-f]+)?\.js}
    end

    test "reserves the piece's box and names it for screen readers", %{doc: doc} do
      [style] = doc |> LazyHTML.query("#post-art") |> LazyHTML.attribute("style")
      assert style =~ "--cols: 40" and style =~ "--rows: 22"

      pre = LazyHTML.query(doc, "#post-art pre[data-ascii-piece='donut']")
      assert [label] = LazyHTML.attribute(pre, "aria-label")
      assert label =~ "torus"
    end

    test "still fits in the first round trip", %{html: html} do
      assert byte_size(:zlib.gzip(html)) < @first_round_trip_bytes
    end
  end

  test "inlined CSS stays within its budget" do
    assert byte_size(:zlib.gzip(Layouts.static_css())) < @inline_css_budget_bytes
  end

  describe "SEO metadata on a post" do
    setup %{conn: conn, post: post} do
      doc = conn |> get(~p"/posts/#{post.slug}") |> html_response(200) |> LazyHTML.from_document()
      %{doc: doc}
    end

    test "titles the page with the post and site name", %{doc: doc} do
      assert doc |> LazyHTML.query("title") |> LazyHTML.text() ==
               "Pattern Matching Is Not Assignment · coltco"
    end

    test "describes the page with the first paragraph", %{doc: doc} do
      assert doc |> LazyHTML.query("meta[name='description']") |> LazyHTML.attribute("content") ==
               ["In Elixir, = is the match operator, not assignment."]
    end

    test "sets a canonical URL and Open Graph tags", %{doc: doc, post: post} do
      [canonical] = doc |> LazyHTML.query("link[rel='canonical']") |> LazyHTML.attribute("href")
      assert String.ends_with?(canonical, "/posts/#{post.slug}")

      assert doc |> LazyHTML.query("meta[property='og:type']") |> LazyHTML.attribute("content") ==
               ["article"]

      assert doc |> LazyHTML.query("meta[property='og:url']") |> LazyHTML.attribute("content") ==
               [canonical]
    end

    test "includes BlogPosting structured data", %{doc: doc} do
      data =
        doc
        |> LazyHTML.query("script[type='application/ld+json']")
        |> LazyHTML.text()
        |> Jason.decode!()

      assert %{
               "@type" => "BlogPosting",
               "headline" => "Pattern Matching Is Not Assignment",
               "datePublished" => "2025-12-14T18:30:00Z"
             } = data
    end

    test "marks up the publish date for machines", %{doc: doc} do
      assert doc |> LazyHTML.query("#post time") |> LazyHTML.attribute("datetime") ==
               ["2025-12-14T18:30:00Z"]
    end
  end

  test "the about page marks itself current in the nav", %{conn: conn} do
    doc = conn |> get(~p"/about") |> html_response(200) |> LazyHTML.from_document()

    assert doc |> LazyHTML.query(".site-nav a[aria-current='page']") |> LazyHTML.text() ==
             "about/"
  end
end
