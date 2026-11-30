defmodule BlogWeb.PostLive.IndexTest do
  use BlogWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Blog.Posts

  setup do
    {:ok, post} = Posts.create_post(%{"title" => "Hello World", "body" => "First post."})
    %{post: post}
  end

  test "the home page is the posts list", %{conn: conn, post: post} do
    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(view, "#posts a[href='/posts/#{post.slug}']")
  end

  test "new post link navigates to the editor", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/posts")

    view |> element("#new-post") |> render_click()

    assert_redirect(view, ~p"/posts/new")
  end

  test "edit link navigates to the post's editor", %{conn: conn, post: post} do
    {:ok, view, _html} = live(conn, ~p"/posts")

    view |> element("#edit-post-#{post.id}") |> render_click()

    assert_redirect(view, ~p"/posts/#{post.id}/edit")
  end

  describe "grouping and search" do
    setup do
      {:ok, _} =
        Posts.create_post(%{
          "title" => "Pattern Matching",
          "body" => "Body.",
          "published_at" => ~U[2025-12-14 18:30:00Z]
        })

      {:ok, _} =
        Posts.create_post(%{
          "title" => "Supervision Trees",
          "body" => "Body.",
          "published_at" => ~U[2026-09-27 08:05:00Z]
        })

      :ok
    end

    test "groups published posts by year, newest first, with drafts last", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/")

      headings =
        view
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#posts h2")
        |> Enum.map(&LazyHTML.text/1)
        |> Enum.map(&String.trim/1)

      assert headings == ["2026/", "2025/", "drafts/"]
    end

    test "counts all posts, then matches while searching", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/")
      assert has_element?(view, "#post-count", "3 posts")

      view |> form("#post-search", %{q: "supervision"}) |> render_change()

      assert has_element?(view, "#post-count", "1 match")
      assert has_element?(view, "#posts a", "Supervision Trees")
      refute has_element?(view, "#posts a", "Pattern Matching")
    end

    test "says so when nothing matches", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/")

      view |> form("#post-search", %{q: "zzz"}) |> render_change()

      assert has_element?(view, "#posts-empty", "no posts match")
      refute has_element?(view, "#posts section")
    end
  end

  test "points search engines at / from /posts", %{conn: conn} do
    html = conn |> get(~p"/posts") |> html_response(200)

    [canonical] =
      html
      |> LazyHTML.from_document()
      |> LazyHTML.query("link[rel='canonical']")
      |> LazyHTML.attribute("href")

    assert URI.parse(canonical).path == "/"
  end
end
