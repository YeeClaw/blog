defmodule BlogWeb.DiscussionLiveTest do
  use BlogWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Blog.Discussions
  alias Blog.Posts

  setup do
    {:ok, post} =
      Posts.create_post(%{"title" => "Pattern Matching", "body" => "The match operator."})

    %{post: post}
  end

  defp discuss_path(post), do: ~p"/posts/#{post.slug}/discuss"

  describe "reading" do
    test "links back to the post", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, discuss_path(post))

      assert has_element?(view, "#discussion-title", "Pattern Matching")
      assert has_element?(view, "#back-to-post[href='/posts/#{post.slug}']")
    end

    test "shows an empty state with no comments", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, discuss_path(post))

      assert has_element?(view, "#no-comments")
      assert has_element?(view, "#comment-count", "0 comments")
    end

    test "lists existing comments with their count", %{conn: conn, post: post} do
      {:ok, first} = Discussions.create_comment(post, %{"author" => "ada", "body" => "First!"})

      {:ok, second} =
        Discussions.create_comment(post, %{"author" => "river", "body" => "Second."})

      {:ok, view, _html} = live(conn, discuss_path(post))

      assert has_element?(view, "#comments-#{first.id}", "First!")
      assert has_element?(view, "#comments-#{second.id}", "river")
      assert has_element?(view, "#comment-count", "2 comments")
      refute has_element?(view, "#no-comments")
    end

    test "shows the live indicator once connected", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, discuss_path(post))
      assert has_element?(view, "#live-indicator")
    end

    test "returns 404 for an unknown post", %{conn: conn} do
      assert_error_sent 404, fn -> get(conn, ~p"/posts/missing/discuss") end
    end
  end

  describe "posting" do
    test "adds the comment and clears the form", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, discuss_path(post))

      view
      |> form("#comment-form", comment: %{author: "ada", body: "Nice post."})
      |> render_submit()

      [comment] = Discussions.list_comments(post)
      assert has_element?(view, "#comments-#{comment.id}", "Nice post.")
      assert has_element?(view, "#comment-count", "1 comment")
      refute has_element?(view, "#comment_body", "Nice post.")
      refute has_element?(view, "#comment_author[value='ada']")
    end

    test "shows errors and saves nothing when fields are blank", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, discuss_path(post))

      view
      |> form("#comment-form", comment: %{author: " ", body: ""})
      |> render_submit()

      assert has_element?(view, "#comment-form", "can't be blank")
      assert Discussions.list_comments(post) == []
    end

    test "counts body characters as you type", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, discuss_path(post))

      view
      |> form("#comment-form", comment: %{author: "ada", body: "hello"})
      |> render_change()

      assert has_element?(view, "#body-counter", "5 / 3000")
    end
  end

  test "shows comments posted elsewhere without a reload", %{conn: conn, post: post} do
    {:ok, view, _html} = live(conn, discuss_path(post))

    {:ok, comment} =
      Discussions.create_comment(post, %{"author" => "mkolb", "body" => "From another tab."})

    assert render(view) =~ "From another tab."
    assert has_element?(view, "#comments-#{comment.id}")
    assert has_element?(view, "#comment-count", "1 comment")
  end

  test "ignores comments on other posts", %{conn: conn, post: post} do
    {:ok, other} = Posts.create_post(%{"title" => "Other", "body" => "Other body."})
    {:ok, view, _html} = live(conn, discuss_path(post))

    {:ok, _} = Discussions.create_comment(other, %{"author" => "ada", "body" => "Elsewhere."})

    refute render(view) =~ "Elsewhere."
    assert has_element?(view, "#comment-count", "0 comments")
  end

  test "sets a distinct title and canonical URL", %{conn: conn, post: post} do
    doc = conn |> get(discuss_path(post)) |> html_response(200) |> LazyHTML.from_document()

    assert doc |> LazyHTML.query("title") |> LazyHTML.text() =~ "Discussion: Pattern Matching"

    [canonical] = doc |> LazyHTML.query("link[rel='canonical']") |> LazyHTML.attribute("href")
    assert URI.parse(canonical).path == "/posts/#{post.slug}/discuss"
  end
end
