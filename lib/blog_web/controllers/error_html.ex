defmodule BlogWeb.ErrorHTML do
  @moduledoc """
  The pages readers see when something goes wrong, for HTML requests. See
  `render_errors` in config/config.exs.

  404 and 500 have their own pages in the Raw Ink style. They're complete
  documents with the static pages' inlined CSS and no JavaScript, and they
  touch neither the database nor the session, so they still render when
  whatever failed was one of those. Any other status gets its plain status
  message.
  """
  use BlogWeb, :html

  embed_templates "error_html/*"

  def render(template, _assigns) do
    Phoenix.Controller.status_message_from_template(template)
  end

  defp request_path(%{conn: %Plug.Conn{request_path: path}}), do: path
  defp request_path(_assigns), do: "that page"

  attr :title, :string, required: true
  slot :inner_block, required: true

  @doc "The shared frame of the error pages: head, header and main."
  def error_page(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <meta name="robots" content="noindex" />
        <title>{@title} · coltco</title>
        <Layouts.static_styles />
      </head>
      <body>
        <header class="site-header">
          <div class="wrap">
            <a class="wordmark" href={~p"/"}><span>~/</span>coltco</a>
            <nav class="site-nav" aria-label="Site">
              <a href={~p"/"}>posts/</a>
              <a href={~p"/about"}>about/</a>
            </nav>
          </div>
        </header>
        <main class="wrap">
          {render_slot(@inner_block)}
        </main>
      </body>
    </html>
    """
  end
end
