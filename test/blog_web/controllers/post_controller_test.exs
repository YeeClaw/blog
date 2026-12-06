defmodule BlogWeb.PostControllerTest do
  use BlogWeb.ConnCase

  alias Blog.Posts

  describe "GET /posts/:slug" do
    setup do
      {:ok, post} =
        Posts.create_post(%{
          "published_at" => DateTime.utc_now(),
          "title" => "Hello World",
          "body" => "First post."
        })

      %{post: post}
    end

    test "links each tag to the filtered posts list", %{conn: conn, post: post} do
      {:ok, post} = Posts.update_post(post, %{"tag_list" => "otp, elixir"})
      doc = conn |> get(~p"/posts/#{post.slug}") |> html_response(200) |> LazyHTML.from_document()

      assert doc |> LazyHTML.query("#post-tags a") |> LazyHTML.attribute("href") ==
               ["/?tag=elixir", "/?tag=otp"]
    end

    test "shows no tag list on an untagged post", %{conn: conn, post: post} do
      doc = conn |> get(~p"/posts/#{post.slug}") |> html_response(200) |> LazyHTML.from_document()

      assert doc |> LazyHTML.query("#post-tags") |> Enum.empty?()
    end

    test "renders the post", %{conn: conn, post: post} do
      doc = conn |> get(~p"/posts/#{post.slug}") |> html_response(200) |> LazyHTML.from_document()

      assert doc |> LazyHTML.query("#post-title") |> LazyHTML.text() == "Hello World"
      assert doc |> LazyHTML.query("#post-body") |> LazyHTML.text() =~ "First post."
    end

    test "handles markdown", %{conn: conn} do
      {:ok, post} =
        Posts.create_post(%{
          "published_at" => DateTime.utc_now(),
          "title" => "Markdown Post",
          "body" => "## Hello, world!\n\n<script>something malicious</script"
        })

      doc = conn |> get(~p"/posts/#{post.slug}") |> html_response(200) |> LazyHTML.from_document()

      assert doc |> LazyHTML.query("#post-body h2") |> LazyHTML.text() =~ "Hello, world!"
      assert doc |> LazyHTML.query("#post-body script") |> Enum.empty?()
    end

    test "links to the discussion page", %{conn: conn, post: post} do
      doc = conn |> get(~p"/posts/#{post.slug}") |> html_response(200) |> LazyHTML.from_document()

      assert doc |> LazyHTML.query("#discuss-link") |> LazyHTML.attribute("href") ==
               ["/posts/hello-world/discuss"]
    end

    test "returns 404 for an unknown slug", %{conn: conn} do
      assert_error_sent 404, fn -> get(conn, ~p"/posts/missing") end
    end
  end

  describe "drafts" do
    setup do
      {:ok, draft} = Posts.create_post(%{"title" => "Not Yet", "body" => "Soon."})
      %{draft: draft}
    end

    test "are hidden from readers", %{conn: conn, draft: draft} do
      assert_error_sent 404, fn -> get(conn, ~p"/posts/#{draft.slug}") end
    end

    test "are hidden from signed-in users who aren't admins", %{conn: conn, draft: draft} do
      conn = sign_in(conn, user_fixture())
      assert_error_sent 404, fn -> get(conn, ~p"/posts/#{draft.slug}") end
    end

    test "can be previewed by an admin", %{conn: conn, draft: draft} do
      conn = conn |> sign_in(user_fixture(admin: true)) |> get(~p"/posts/#{draft.slug}")
      assert html_response(conn, 200) =~ "Not Yet"
    end
  end

  test "a post page sets no cookie for a reader", %{conn: conn} do
    {:ok, post} =
      Posts.create_post(%{
        "title" => "Cacheable",
        "body" => "x",
        "published_at" => DateTime.utc_now()
      })

    conn = get(conn, ~p"/posts/#{post.slug}")
    assert get_resp_header(conn, "set-cookie") == []
  end
end
