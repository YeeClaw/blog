defmodule BlogWeb.PageController do
  use BlogWeb, :controller

  alias Blog.Markdown
  alias Blog.Posts
  alias BlogWeb.PostHTML
  alias BlogWeb.UserAuth

  # /about shows the special .about post, written in the editor like any
  # post. Until it's written and published, readers get the placeholder page.
  # Admins see the draft as it stands, with a link to edit it.
  def about(conn, _params) do
    admin? = UserAuth.admin?(conn.assigns[:current_user])
    about = Posts.get_about(drafts?: admin?)
    written? = about != nil and String.trim(about.body) != ""

    render(conn, :about,
      about: about,
      body_html: if(written?, do: Markdown.to_html(about.body)),
      admin?: admin?,
      status: about && Posts.status(about),
      page_title: "about",
      meta_description:
        if(written?,
          do: PostHTML.excerpt(about.body),
          else: "Who writes this blog, and how the site is built."
        ),
      canonical_url: url(~p"/about"),
      nav: :about
    )
  end
end
