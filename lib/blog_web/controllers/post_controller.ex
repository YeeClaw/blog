defmodule BlogWeb.PostController do
  use BlogWeb, :controller

  alias Blog.Posts
  alias BlogWeb.PostHTML

  def show(conn, %{"slug" => slug}) do
    # Drafts 404 for everyone but an admin previewing them.
    post =
      Posts.get_post_by_slug!(slug, drafts?: BlogWeb.UserAuth.admin?(conn.assigns.current_user))

    render(conn, :show, PostHTML.page_assigns(post))
  end
end
