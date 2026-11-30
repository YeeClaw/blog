defmodule BlogWeb.PageController do
  use BlogWeb, :controller

  def about(conn, _params) do
    render(conn, :about,
      page_title: "about",
      meta_description: "Who writes this blog, and how the site is built.",
      canonical_url: url(~p"/about"),
      nav: :about
    )
  end
end
