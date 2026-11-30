defmodule BlogWeb.PostLive.Index do
  use BlogWeb, :live_view

  alias Blog.Posts
  alias BlogWeb.UserAuth

  def mount(_params, _session, socket) do
    # Drafts, and the links to write and edit, are only for admins.
    admin? = UserAuth.admin?(socket.assigns.current_user)
    posts = Posts.list_posts(drafts?: admin?)

    {:ok,
     socket
     |> assign(
       page_title: nil,
       meta_description: "Posts on Elixir, Phoenix and building this blog.",
       # "/" and "/posts" serve this page; the canonical URL tells search engines which to index.
       canonical_url: url(~p"/"),
       query: "",
       admin?: admin?,
       total_count: length(posts)
     )
     |> show_posts(posts)}
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} nav={:posts} current_user={@current_user} current_path={@current_path}>
      <div class="mb-5 flex flex-wrap items-baseline justify-between gap-4">
        <h1 class="m-0 font-mono text-[1.625rem] leading-tight font-bold tracking-tight text-head sm:text-[2.125rem]">
          posts/
        </h1>
        <.link
          :if={@admin?}
          navigate={~p"/posts/new"}
          id="new-post"
          class="inline-flex min-h-11 items-center font-mono text-[0.9375rem]"
        >
          + new post
        </.link>
      </div>

      <form
        id="post-search"
        role="search"
        phx-change="search"
        phx-submit="search"
        class="sticky top-0 z-10 -mx-4 bg-paper px-4 py-2 sm:static sm:mx-0 sm:px-0"
      >
        <label for="post-search-q" class="mb-1.5 block font-mono text-[0.8125rem] text-muted">
          search titles
        </label>
        <div class="flex min-h-12 items-center gap-2.5 border-b-2 border-accent bg-panel px-3 font-mono">
          <span aria-hidden="true" class="font-bold text-accent">/</span>
          <input
            id="post-search-q"
            type="search"
            name="q"
            value={@query}
            phx-debounce="300"
            placeholder="pattern, supervision, 14kb..."
            autocomplete="off"
            enterkeyhint="search"
            class="min-w-0 flex-1 border-0 bg-transparent py-3 text-base text-ink focus:outline-none"
          />
        </div>
      </form>

      <p id="post-count" aria-live="polite" class="mt-2.5 mb-7 font-mono text-[0.8125rem] text-muted">
        {status_line(@query, @match_count, @total_count)}
      </p>

      <%!-- Outside the stream container: content inside phx-update="stream" that isn't a
           stream item isn't reliably re-rendered, and this message depends on @query. --%>
      <div
        :if={@match_count == 0}
        id="posts-empty"
        class="border-t-2 border-dashed border-accent pt-4 font-mono text-[0.9375rem]"
      >
        <%= if @query == "" do %>
          no posts yet
        <% else %>
          no posts match "{@query}"
        <% end %>
      </div>

      <div id="posts" phx-update="stream" class="flex flex-col gap-7 sm:gap-9">
        <section :for={{dom_id, group} <- @streams.groups} id={dom_id}>
          <h2 class="m-0 mb-1 border-b-2 border-dashed border-accent pb-1.5 font-mono text-sm font-bold text-accent">
            {group.label}/
          </h2>
          <ul class="m-0 list-none p-0">
            <li :for={post <- group.posts} class="border-b border-dashed border-rule sm:border-0">
              <div class="flex flex-col gap-0.5 py-3 sm:flex-row sm:items-baseline sm:gap-5 sm:py-2">
                <span class="shrink-0 font-mono text-xs text-muted sm:text-[0.8125rem]">
                  {day(post)}
                </span>
                <a
                  href={~p"/posts/#{post.slug}"}
                  class="font-mono text-[0.9375rem] leading-snug text-ink underline decoration-accent decoration-2 underline-offset-4"
                >
                  {post.title}
                </a>
                <.link
                  :if={@admin?}
                  navigate={~p"/posts/#{post.id}/edit"}
                  id={"edit-post-#{post.id}"}
                  class="font-mono text-xs sm:ml-auto"
                  aria-label={"Edit #{post.title}"}
                >
                  edit
                </.link>
              </div>
            </li>
          </ul>
        </section>
      </div>
    </Layouts.app>
    """
  end

  def handle_event("search", %{"q" => term}, socket) do
    term = String.trim(term)
    drafts? = [drafts?: socket.assigns.admin?]

    posts =
      if term == "", do: Posts.list_posts(drafts?), else: Posts.search_posts(term, drafts?)

    {:noreply, socket |> assign(query: term) |> show_posts(posts)}
  end

  # Streams can't be counted or grouped, so the posts are grouped here and each
  # year becomes one stream item. Re-streaming with reset: true replaces them all.
  defp show_posts(socket, posts) do
    socket
    |> assign(match_count: length(posts))
    |> stream(:groups, group_by_year(posts), reset: true)
  end

  defp group_by_year(posts) do
    posts
    |> Enum.sort_by(&sort_key/1, :desc)
    |> Enum.chunk_by(&group_label/1)
    |> Enum.map(fn [first | _] = group ->
      label = group_label(first)
      %{id: label, label: label, posts: group}
    end)
  end

  # Scheduled posts first (only admins see them), then published posts
  # newest first, then drafts last.
  defp sort_key(post) do
    case Posts.status(post) do
      :scheduled -> {2, DateTime.to_iso8601(post.published_at)}
      :published -> {1, DateTime.to_iso8601(post.published_at)}
      :draft -> {0, NaiveDateTime.to_iso8601(post.inserted_at)}
    end
  end

  defp group_label(post) do
    case Posts.status(post) do
      :scheduled -> "scheduled"
      :published -> Integer.to_string(post.published_at.year)
      :draft -> "drafts"
    end
  end

  defp day(post) do
    case Posts.status(post) do
      :scheduled -> Calendar.strftime(post.published_at, "%Y-%m-%d")
      :published -> Calendar.strftime(post.published_at, "%m-%d")
      :draft -> "draft"
    end
  end

  defp status_line("", _matches, 1), do: "1 post"
  defp status_line("", _matches, total), do: "#{total} posts"
  defp status_line(_query, 1, _total), do: "1 match"
  defp status_line(_query, matches, _total), do: "#{matches} matches"
end
