defmodule BlogWeb.DiscussionLiveTest do
  use BlogWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Blog.Discussions
  alias Blog.Posts

  setup %{conn: conn} do
    {:ok, post} =
      Posts.create_post(%{
        "published_at" => DateTime.utc_now(),
        "title" => "Pattern Matching",
        "body" => "The match operator."
      })

    # Rate limits count per IP and outlive each test, so every test here
    # posts from its own address, as a different reader would.
    %{post: post, conn: Plug.Test.put_peer_data(conn, peer())}
  end

  defp peer do
    n = System.unique_integer([:positive])

    %{
      address: {10, rem(div(n, 65_536), 256), rem(div(n, 256), 256), rem(n, 256)},
      port: 1,
      ssl_cert: nil
    }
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
    {:ok, other} =
      Posts.create_post(%{
        "published_at" => DateTime.utc_now(),
        "title" => "Other",
        "body" => "Other body."
      })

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

  # A chain of replies `length` deep below one top-level comment, returned
  # top first.
  defp chain(post, length) do
    {:ok, root} = Discussions.create_comment(post, %{"author" => "ada", "body" => "depth 0"})

    Enum.scan(1..(length - 1)//1, root, fn depth, parent ->
      {:ok, reply} =
        Discussions.create_reply(post, parent, %{"author" => "river", "body" => "depth #{depth}"})

      reply
    end)
    |> then(&[root | &1])
  end

  describe "threads" do
    test "nests replies inside their parent's thread", %{conn: conn, post: post} do
      [root, reply] = chain(post, 2)
      {:ok, view, _html} = live(conn, discuss_path(post))

      assert has_element?(view, "#comments-#{root.id} #replies-#{root.id} #comment-#{reply.id}")
      assert has_element?(view, "#toggle-#{root.id}[aria-expanded='true']")
      refute has_element?(view, "#toggle-#{reply.id}")
      assert has_element?(view, "#comment-count", "2 comments")
    end

    test "replying inline adds the reply under its parent", %{conn: conn, post: post} do
      {:ok, root} = Discussions.create_comment(post, %{"author" => "ada", "body" => "Top."})
      {:ok, view, _html} = live(conn, discuss_path(post))

      refute has_element?(view, "#reply-form-#{root.id}")
      view |> element("#reply-to-#{root.id}") |> render_click()
      assert has_element?(view, "#reply-form-#{root.id}")

      view
      |> form("#reply-form-#{root.id}", reply: %{author: "river", body: "Agreed."})
      |> render_submit()

      [_, reply] = Discussions.list_comments(post)
      assert reply.parent_id == root.id
      assert has_element?(view, "#replies-#{root.id} #comment-#{reply.id}", "Agreed.")
      refute has_element?(view, "#reply-form-#{root.id}")
      assert has_element?(view, "#comment-count", "2 comments")
    end

    test "an invalid reply keeps the form open with errors", %{conn: conn, post: post} do
      {:ok, root} = Discussions.create_comment(post, %{"author" => "ada", "body" => "Top."})
      {:ok, view, _html} = live(conn, discuss_path(post))

      view |> element("#reply-to-#{root.id}") |> render_click()

      view
      |> form("#reply-form-#{root.id}", reply: %{author: "", body: ""})
      |> render_submit()

      assert has_element?(view, "#reply-form-#{root.id}", "can't be blank")
      assert length(Discussions.list_comments(post)) == 1
    end

    test "cancel closes the reply form", %{conn: conn, post: post} do
      {:ok, root} = Discussions.create_comment(post, %{"author" => "ada", "body" => "Top."})
      {:ok, view, _html} = live(conn, discuss_path(post))

      view |> element("#reply-to-#{root.id}") |> render_click()
      view |> element("#cancel-reply-#{root.id}") |> render_click()

      refute has_element?(view, "#reply-form-#{root.id}")
    end

    test "shows replies posted elsewhere in the right thread", %{conn: conn, post: post} do
      [root] = chain(post, 1)
      {:ok, view, _html} = live(conn, discuss_path(post))

      {:ok, reply} =
        Discussions.create_reply(post, root, %{"author" => "zed", "body" => "From afar."})

      assert has_element?(view, "#replies-#{root.id} #comment-#{reply.id}", "From afar.")
    end

    test "hands deep branches to a continue link", %{conn: conn, post: post} do
      comments = chain(post, 8)
      {:ok, view, _html} = live(conn, discuss_path(post))

      # Phones stop at depth 3: depth 4 and 5 render, hidden on small screens.
      d3 = Enum.at(comments, 3)
      assert has_element?(view, "#continue-#{d3.id}.sm\\:hidden")
      assert has_element?(view, "#replies-#{d3.id}.hidden")

      # Desktops stop at depth 5: depth 6 and below are not on the page.
      d5 = Enum.at(comments, 5)
      assert has_element?(view, "#continue-#{d5.id}", "2 replies")
      refute has_element?(view, "#comment-#{Enum.at(comments, 6).id}")
    end
  end

  describe "the thread page" do
    test "shows one branch from the comment down", %{conn: conn, post: post} do
      comments = chain(post, 8)
      d5 = Enum.at(comments, 5)

      {:ok, index, _html} = live(conn, discuss_path(post))

      {:ok, view, _html} =
        index |> element("#continue-#{d5.id}") |> render_click() |> follow_redirect(conn)

      assert has_element?(view, "#comments-#{d5.id}")
      assert has_element?(view, "#comment-#{Enum.at(comments, 7).id}")
      refute has_element?(view, "#comment-#{Enum.at(comments, 4).id}")
      assert has_element?(view, "#thread-context", "river")
      assert has_element?(view, "#back-to-discussion")
      refute has_element?(view, "#comment-form")
    end

    test "returns 404 for a comment on another post", %{conn: conn, post: post} do
      {:ok, other} =
        Posts.create_post(%{
          "published_at" => DateTime.utc_now(),
          "title" => "Other",
          "body" => "Other body."
        })

      {:ok, foreign} = Discussions.create_comment(other, %{"author" => "ada", "body" => "Hi."})

      assert_error_sent 404, fn -> get(conn, "#{discuss_path(post)}/#{foreign.id}") end
      assert_error_sent 404, fn -> get(conn, "#{discuss_path(post)}/nope") end
    end

    test "has its own canonical URL", %{conn: conn, post: post} do
      [root] = chain(post, 1)
      path = "#{discuss_path(post)}/#{root.id}"
      doc = conn |> get(path) |> html_response(200) |> LazyHTML.from_document()

      [canonical] = doc |> LazyHTML.query("link[rel='canonical']") |> LazyHTML.attribute("href")
      assert URI.parse(canonical).path == path
    end
  end

  describe "reactions" do
    test "reacting to the post toggles your reaction", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, discuss_path(post))
      refute has_element?(view, "#react-post-heart")

      view |> element("#pick-post-heart") |> render_click()
      assert has_element?(view, "#react-post-heart[aria-pressed='true']", "1")

      view |> element("#react-post-heart") |> render_click()
      refute has_element?(view, "#react-post-heart")
    end

    test "reacting to a comment updates that comment", %{conn: conn, post: post} do
      [root] = chain(post, 1)
      {:ok, view, _html} = live(conn, discuss_path(post))

      view |> element("#pick-#{root.id}-idea") |> render_click()
      assert has_element?(view, "#react-#{root.id}-idea[aria-pressed='true']", "1")
      refute has_element?(view, "#react-post-idea")
    end

    test "shows other readers' reactions live, not as yours", %{conn: conn, post: post} do
      [root] = chain(post, 1)
      {:ok, view, _html} = live(conn, discuss_path(post))

      {:ok, _} = Discussions.toggle_reaction(root, "someone-else", :laugh)

      assert has_element?(view, "#react-#{root.id}-laugh[aria-pressed='false']", "1")
    end

    test "the same browser keeps its reactions across visits", %{conn: conn, post: post} do
      conn = get(conn, discuss_path(post))
      {:ok, view, _html} = live(conn, discuss_path(post))
      view |> element("#pick-post-thumbs_up") |> render_click()

      {:ok, view, _html} = live(recycle(conn), discuss_path(post))
      assert has_element?(view, "#react-post-thumbs_up[aria-pressed='true']")
    end

    test "ignores unknown kinds and targets", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, discuss_path(post))

      render_click(view, "react", %{"target" => "post", "kind" => "rocket"})
      render_click(view, "react", %{"target" => "999999", "kind" => "heart"})

      assert Discussions.reaction_counts(post, nil) == %{}
    end
  end

  describe "rate limits" do
    test "mistakes don't use up the budget", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, discuss_path(post))

      for _ <- 1..5 do
        view |> form("#comment-form", comment: %{author: "", body: ""}) |> render_submit()
      end

      view
      |> form("#comment-form", comment: %{author: "ada", body: "Fixed it."})
      |> render_submit()

      assert [%{body: "Fixed it."}] = Discussions.list_comments(post)
      refute has_element?(view, "#flash-error")
    end

    test "stops a sixth comment in a minute", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, discuss_path(post))

      for n <- 1..6 do
        view
        |> form("#comment-form", comment: %{author: "ada", body: "Comment #{n}"})
        |> render_submit()
      end

      assert length(Discussions.list_comments(post)) == 5
      assert has_element?(view, "#flash-error", "slow down")
      # The rejected comment stays in the form to post later.
      assert has_element?(view, "#comment_body", "Comment 6")
    end

    test "replies share the comment budget", %{conn: conn, post: post} do
      {:ok, root} = Discussions.create_comment(post, %{"author" => "ada", "body" => "Top."})
      {:ok, view, _html} = live(conn, discuss_path(post))

      for n <- 1..6 do
        view |> element("#reply-to-#{root.id}") |> render_click()

        view
        |> form("#reply-form-#{root.id}", reply: %{author: "river", body: "Reply #{n}"})
        |> render_submit()
      end

      assert length(Discussions.list_comments(post)) == 6
      assert has_element?(view, "#flash-error", "slow down")
      assert has_element?(view, "#reply-form-#{root.id} #reply_body", "Reply 6")
    end

    test "stops reactions past the limit", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, discuss_path(post))

      for _ <- 1..31, do: render_click(view, "react", %{"target" => "post", "kind" => "heart"})

      # 30 toggles cancel out; the 31st, which would add it again, is refused.
      refute has_element?(view, "#react-post-heart")
      assert has_element?(view, "#flash-error", "slow down")
    end

    test "counts each reader separately", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, discuss_path(post))

      for n <- 1..5 do
        view
        |> form("#comment-form", comment: %{author: "ada", body: "Comment #{n}"})
        |> render_submit()
      end

      other =
        Plug.Test.put_peer_data(build_conn(), %{address: {192, 0, 2, 9}, port: 1, ssl_cert: nil})

      {:ok, view, _html} = live(other, discuss_path(post))

      view
      |> form("#comment-form", comment: %{author: "river", body: "Mine."})
      |> render_submit()

      assert length(Discussions.list_comments(post)) == 6
    end
  end

  describe "accounts" do
    test "anonymous readers get an optional name and no sign-in prompt", %{
      conn: conn,
      post: post
    } do
      {:ok, view, _html} = live(conn, discuss_path(post))

      assert has_element?(view, "#comment-identity #comment_author")
      assert has_element?(view, "#comment-posting-as", "posting as anonymous")
      refute has_element?(view, "#comment-form a[href*='/auth/sign-in']")
    end

    test "the note follows the name as it's typed", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, discuss_path(post))

      view |> form("#comment-form", comment: %{author: " ada ", body: ""}) |> render_change()
      assert has_element?(view, "#comment-posting-as", "posting as ada")
    end

    test "a blank name posts as anonymous", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, discuss_path(post))

      view |> form("#comment-form", comment: %{author: "", body: "Drive-by."}) |> render_submit()

      assert [%{author: "anonymous", user_id: nil}] = Discussions.list_comments(post)
    end

    test "replies show who they'll post as", %{conn: conn, post: post} do
      {:ok, root} = Discussions.create_comment(post, %{"author" => "ada", "body" => "Top."})
      {:ok, view, _html} = live(conn, discuss_path(post))

      view |> element("#reply-to-#{root.id}") |> render_click()
      assert has_element?(view, "#reply-posting-as-#{root.id}", "posting as anonymous")

      view |> form("#reply-form-#{root.id}", reply: %{author: "river"}) |> render_change()
      assert has_element?(view, "#reply-posting-as-#{root.id}", "posting as river")
    end

    test "a member called anonymous doesn't take the name from everyone", %{
      conn: conn,
      post: post
    } do
      user_fixture(username: "anonymous")
      {:ok, view, _html} = live(conn, discuss_path(post))

      view
      |> form("#comment-form", comment: %{author: "", body: "Still works."})
      |> render_submit()

      assert [%{author: "anonymous", user_id: nil}] = Discussions.list_comments(post)
    end

    test "anonymous readers can't post as a registered user", %{conn: conn, post: post} do
      user_fixture(username: "austin")
      {:ok, view, _html} = live(conn, discuss_path(post))

      view
      |> form("#comment-form", comment: %{author: "Austin", body: "Totally me."})
      |> render_submit()

      assert has_element?(view, "#comment-form", "belongs to a coltco account")
      assert Discussions.list_comments(post) == []
    end

    test "warns while typing a registered name", %{conn: conn, post: post} do
      user_fixture(username: "austin")
      {:ok, view, _html} = live(conn, discuss_path(post))

      view |> form("#comment-form", comment: %{author: "austin", body: ""}) |> render_change()
      assert has_element?(view, "#comment-form", "belongs to a coltco account")
    end

    test "signed-in users comment as themselves", %{conn: conn, post: post} do
      user = user_fixture(username: "austin")
      {:ok, view, _html} = live(sign_in(conn, user), discuss_path(post))

      refute has_element?(view, "#comment_author")
      assert has_element?(view, "#comment-posting-as", "posting as ~austin")
      assert has_element?(view, "#comment-posting-as-sign-out")

      view |> form("#comment-form", comment: %{body: "Hello from me."}) |> render_submit()

      [comment] = Discussions.list_comments(post)
      assert comment.user_id == user.id
      assert has_element?(view, "#comment-#{comment.id}", "~")
    end

    test "signed-in users reply as themselves", %{conn: conn, post: post} do
      user = user_fixture(username: "austin")
      {:ok, root} = Discussions.create_comment(post, %{"author" => "ada", "body" => "Top."})
      {:ok, view, _html} = live(sign_in(conn, user), discuss_path(post))

      view |> element("#reply-to-#{root.id}") |> render_click()
      refute has_element?(view, "#reply_author")

      view |> form("#reply-form-#{root.id}", reply: %{body: "Thanks."}) |> render_submit()

      assert [_, %{author: "austin", user_id: user_id}] = Discussions.list_comments(post)
      assert user_id == user.id
    end

    test "anonymous comments show without the account mark", %{conn: conn, post: post} do
      {:ok, c} = Discussions.create_comment(post, %{"author" => "ada", "body" => "Hi."})
      {:ok, view, _html} = live(conn, discuss_path(post))

      refute has_element?(view, "#comment-#{c.id} .sr-only", "coltco account")
    end
  end

  test "drafts have no discussion page", %{conn: conn} do
    {:ok, draft} = Posts.create_post(%{"title" => "Draft", "body" => "x"})
    assert_error_sent 404, fn -> get(conn, discuss_path(draft)) end
  end
end
