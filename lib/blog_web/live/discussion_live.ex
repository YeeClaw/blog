defmodule BlogWeb.DiscussionLive do
  @moduledoc """
  The discussion page for a post: its comments, updated live as readers post
  them, and a form to add one. It lives on its own route so the post page
  itself stays static.
  """
  use BlogWeb, :live_view

  alias Blog.Discussions
  alias Blog.Discussions.Comment
  alias Blog.Posts
  alias BlogWeb.PostHTML

  @body_max 3000

  def mount(%{"slug" => slug}, _session, socket) do
    post = Posts.get_post_by_slug!(slug)
    comments = Discussions.list_comments(post)

    if connected?(socket), do: Discussions.subscribe(post)

    {:ok,
     socket
     |> assign(
       post: post,
       comment_count: length(comments),
       body_length: 0,
       live?: connected?(socket),
       page_title: "Discussion: #{post.title}",
       meta_description: "Reader discussion of “#{post.title}”. " <> PostHTML.excerpt(post.body),
       canonical_url: url(~p"/posts/#{post.slug}/discuss")
     )
     |> assign_form(Discussions.change_comment(%Comment{}))
     |> stream(:comments, comments)}
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <a
        id="back-to-post"
        href={~p"/posts/#{@post.slug}"}
        class="mb-1 inline-flex min-h-11 items-center font-mono text-[0.8125rem]"
      >
        &lt;- back to the post
      </a>
      <h1
        id="discussion-title"
        class="m-0 mb-3 font-mono text-2xl leading-tight font-bold tracking-tight text-head [text-wrap:balance] sm:text-[2.125rem]"
      >
        {@post.title}
      </h1>
      <div class="flex flex-wrap items-center justify-between gap-x-4 border-b-2 border-dashed border-accent pb-2 font-mono text-[0.8125rem] text-muted">
        <span class="inline-flex items-center gap-3">
          <span id="comment-count">{count_label(@comment_count)}</span>
          <span :if={@live?} id="live-indicator" class="inline-flex items-center gap-1.5 text-accent">
            <span aria-hidden="true" class="size-2 rounded-full bg-accent"></span> live
          </span>
        </span>
        <a href="#comment-form" class="inline-flex min-h-11 items-center">leave a comment</a>
      </div>

      <p
        :if={@comment_count == 0}
        id="no-comments"
        class="py-6 font-mono text-[0.9375rem] text-muted"
      >
        no comments yet. start the discussion below.
      </p>

      <ol id="comments" phx-update="stream" class="m-0 list-none p-0">
        <li
          :for={{dom_id, comment} <- @streams.comments}
          id={dom_id}
          class="flex flex-col gap-1 border-b border-dashed border-rule py-5 sm:py-6"
        >
          <div class="flex flex-wrap items-baseline gap-3 font-mono text-[0.8125rem]">
            <span class="font-bold text-head">{comment.author}</span>
            <time datetime={iso8601(comment.inserted_at)} class="text-muted">
              {posted_at(comment.inserted_at)}
            </time>
          </div>
          <p class="m-0 [overflow-wrap:anywhere] whitespace-pre-line">{comment.body}</p>
        </li>
      </ol>

      <section aria-labelledby="new-comment-heading" class="mt-8 sm:mt-12">
        <h2
          id="new-comment-heading"
          class="m-0 mb-4 font-mono text-base font-bold tracking-wide text-head uppercase sm:text-lg"
        >
          Leave a comment
        </h2>
        <.form for={@form} id="comment-form" phx-change="validate" phx-submit="save">
          <.input
            field={@form[:author]}
            type="text"
            label="name"
            autocomplete="nickname"
            maxlength="50"
          />
          <div class="relative">
            <span
              id="body-counter"
              aria-live="polite"
              class={[
                "absolute top-0 right-0 font-mono text-[0.8125rem]",
                if(@body_length > body_max(), do: "text-error", else: "text-muted")
              ]}
            >
              {@body_length} / {body_max()}
            </span>
            <.input field={@form[:body]} type="textarea" label="comment" rows="6" />
          </div>
          <.button
            id="post-comment"
            variant="primary"
            phx-disable-with="posting..."
            class="inline-flex min-h-13 w-full cursor-pointer items-center justify-center bg-accent px-5 font-mono text-[0.9375rem] font-bold text-on-accent hover:bg-ink hover:text-paper sm:min-h-12 sm:w-auto"
          >
            -&gt; post comment
          </.button>
        </.form>
      </section>
    </Layouts.app>
    """
  end

  def handle_event("validate", %{"comment" => params}, socket) do
    changeset =
      %Comment{}
      |> Discussions.change_comment(params)
      |> Map.put(:action, :validate)

    {:noreply,
     socket
     |> assign(body_length: String.length(params["body"] || ""))
     |> assign_form(changeset)}
  end

  def handle_event("save", %{"comment" => params}, socket) do
    case Discussions.create_comment(socket.assigns.post, params) do
      {:ok, _comment} ->
        # The new comment reaches this page, like every other open one, through
        # the PubSub broadcast handled in handle_info/2.
        {:noreply,
         socket
         |> assign(body_length: 0)
         |> assign_form(Discussions.change_comment(%Comment{}))}

      {:error, changeset} ->
        {:noreply, assign_form(socket, changeset)}
    end
  end

  def handle_info({:comment_created, comment}, socket) do
    {:noreply,
     socket
     |> update(:comment_count, &(&1 + 1))
     |> stream_insert(:comments, comment)}
  end

  defp assign_form(socket, changeset), do: assign(socket, form: to_form(changeset))

  defp body_max, do: @body_max

  defp count_label(1), do: "1 comment"
  defp count_label(n), do: "#{n} comments"

  # Comment timestamps are naive UTC.
  defp iso8601(naive), do: NaiveDateTime.to_iso8601(naive) <> "Z"
  defp posted_at(naive), do: Calendar.strftime(naive, "%Y-%m-%d %H:%M UTC")
end
