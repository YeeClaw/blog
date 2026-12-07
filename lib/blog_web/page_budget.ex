defmodule BlogWeb.PageBudget do
  @moduledoc """
  How big a post's page is when it's published, against two budgets.

  TCP slow start sends about 10 segments (~14 KB) in the first round trip
  (RFC 6928) and doubles each round trip after. So:

    * **first round trip** (14 KB): the gzipped HTML. A page this small
      paints after one round trip.
    * **two round trips** (43 KB): the HTML plus everything the page then
      downloads, which today is only a post's ascii art: `art.js` and the
      chunks esbuild split out for it.

  The HTML is the real page: the post template inside the static layout,
  rendered as a reader sees it. The art sizes are the built files in
  `priv/static/assets/js`, gzipped. Before `mix esbuild art` has run they
  are unknown, and `measure/1` says so.
  """

  alias Blog.Posts.Post
  alias BlogWeb.{Layouts, PostHTML}

  @first_round_trip 14_000
  @two_round_trips 43_000

  @type t :: %{
          html: non_neg_integer(),
          art: non_neg_integer() | nil,
          total: non_neg_integer() | nil,
          first_round_trip: pos_integer(),
          two_round_trips: pos_integer()
        }

  @doc "The first round trip's budget, in bytes."
  def first_round_trip, do: @first_round_trip

  @doc "The two round trips' budget, in bytes."
  def two_round_trips, do: @two_round_trips

  @doc """
  Measures `post` as it would be published. Unsaved posts work too: a
  missing title, body or timestamp is filled in, and `tags` should hold the
  tags the post would get.
  """
  @spec measure(Post.t()) :: t()
  def measure(%Post{} = post) do
    html = post |> render_page() |> gzip_size()
    art = art_size(post.art)

    %{
      html: html,
      art: art,
      total: art && html + art,
      first_round_trip: @first_round_trip,
      two_round_trips: @two_round_trips
    }
  end

  @doc "The page's full HTML, as a reader (not signed in) gets it."
  @spec render_page(Post.t()) :: iodata()
  def render_page(post) do
    post = %{
      post
      | title: post.title || "",
        body: post.body || "",
        slug: post.slug || "",
        updated_at: post.updated_at || NaiveDateTime.utc_now()
    }

    assigns =
      post
      |> PostHTML.page_assigns()
      |> Map.new()
      |> Map.merge(%{
        conn: %Plug.Conn{request_path: "/posts/#{post.slug}"},
        current_user: nil
      })

    assigns
    |> Map.put(:inner_content, PostHTML.show(assigns))
    |> Layouts.static_root()
    |> Phoenix.HTML.Safe.to_iodata()
  end

  defp art_size(nil), do: 0

  defp art_size(name) do
    dir = Application.app_dir(:blog, "priv/static/assets/js")
    # esbuild names each chunk after its source, plus an 8-character hash.
    # phx.digest's copies add another hash, which this pattern leaves out.
    piece = ~r/^#{Regex.escape(name)}-[A-Z0-9]{8}\.js$/

    with {:ok, chunks} <- File.ls(Path.join(dir, "art")),
         [piece_file] <- Enum.filter(chunks, &Regex.match?(piece, &1)),
         {:ok, entry} <- File.read(Path.join(dir, "art.js")) do
      # art.js loads esbuild's shared chunks itself, then the piece.
      shared =
        for chunk <- chunks, String.starts_with?(chunk, "chunk-"), do: Path.join("art", chunk)

      [piece_file |> then(&Path.join("art", &1)) | shared]
      |> Enum.map(&(dir |> Path.join(&1) |> File.read!() |> gzip_size()))
      |> Enum.sum()
      |> Kernel.+(gzip_size(entry))
    else
      _ -> nil
    end
  end

  defp gzip_size(iodata), do: iodata |> :zlib.gzip() |> byte_size()
end
