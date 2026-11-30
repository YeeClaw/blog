defmodule BlogWeb.DiscussionLive do
  @moduledoc """
  The discussion page for a post: nested comment threads and emoji reactions,
  updated live as readers post and react, and a form to add a comment. It
  lives on its own route so the post page itself stays static.

  `:index` shows every thread. `:thread` shows one comment and its replies,
  for branches nested too deeply to read on the main page.

  Each stream item is a whole top-level thread, with its replies rendered
  inside it. A new reply or reaction re-inserts only the thread it belongs
  to. Collapsing threads happens in the browser with JS commands, so it costs
  no round trip.
  """
  use BlogWeb, :live_view

  alias Blog.Discussions
  alias Blog.Discussions.Comment
  alias Blog.Discussions.Reaction
  alias Blog.Posts
  alias BlogWeb.PostHTML

  @body_max 3000

  # Phones indent up to 3 levels and show 4 (depths 0 to 3); desktops indent
  # up to 5 and show 6. Deeper replies move to the :thread page. The HTML is
  # the same for both: CSS breakpoints pick which limits apply.
  @phone_indent_cap 3
  @desktop_indent_cap 5
  @phone_max_depth 4
  @desktop_max_depth 6

  @emoji %{
    thumbs_up: {"👍", "thumbs up"},
    idea: {"💡", "insightful"},
    heart: {"❤️", "love"},
    laugh: {"😂", "funny"},
    confused: {"😕", "confused"}
  }
  @kinds_by_name Map.new(Reaction.kinds(), &{Atom.to_string(&1), &1})

  def mount(%{"slug" => slug}, session, socket) do
    post = Posts.get_post_by_slug!(slug)

    if connected?(socket), do: Discussions.subscribe(post)

    reactor_id = session["reactor_id"]

    {:ok,
     socket
     |> assign(
       post: post,
       reactor_id: reactor_id,
       # Rate limits count per IP, falling back to the browser's id when the
       # IP is unknown, and to one shared key if both are, since a nil key
       # would mean no limit. Connect info only exists while connected.
       rate_key:
         (connected?(socket) && BlogWeb.ClientIP.from_socket(socket)) || reactor_id ||
           "unknown",
       reactions: Discussions.reaction_counts(post, reactor_id),
       replying_to: nil,
       body_length: 0,
       live?: connected?(socket)
     )
     |> assign_form(comment_changeset(socket))
     |> assign_reply_form(comment_changeset(socket))}
  end

  def handle_params(params, _uri, socket) do
    post = socket.assigns.post
    comments = Discussions.list_comments(post)
    threads = Discussions.build_threads(comments)

    socket =
      case socket.assigns.live_action do
        :index ->
          socket
          |> assign(
            focus: nil,
            focus_parent: nil,
            page_title: "Discussion: #{post.title}",
            meta_description:
              "Reader discussion of “#{post.title}”. " <> PostHTML.excerpt(post.body),
            canonical_url: url(~p"/posts/#{post.slug}/discuss")
          )
          |> stream(:comments, threads, reset: true)

        :thread ->
          focus = find_focus!(threads, params["comment_id"])

          parent =
            focus.comment.parent_id && Enum.find(comments, &(&1.id == focus.comment.parent_id))

          socket
          |> assign(
            focus: focus.id,
            focus_parent: parent,
            page_title: "Thread from #{focus.comment.author}: #{post.title}",
            meta_description: String.slice(focus.comment.body, 0, 155),
            canonical_url: url(~p"/posts/#{post.slug}/discuss/#{focus.id}")
          )
          |> stream(:comments, [focus], reset: true)
      end

    {:noreply, assign(socket, comment_count: length(comments))}
  end

  defp find_focus!(threads, comment_id) do
    with {id, ""} <- Integer.parse(comment_id || ""),
         %{} = focus <- Discussions.find_thread(threads, id) do
      focus
    else
      _ -> raise Ecto.NoResultsError, queryable: Comment
    end
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} current_path={@current_path}>
      <a
        :if={@live_action == :index}
        id="back-to-post"
        href={~p"/posts/#{@post.slug}"}
        class="mb-1 inline-flex min-h-11 items-center font-mono text-[0.8125rem]"
      >
        &lt;- back to the post
      </a>
      <.link
        :if={@live_action == :thread}
        id="back-to-discussion"
        navigate={~p"/posts/#{@post.slug}/discuss"}
        class="mb-1 inline-flex min-h-11 items-center font-mono text-[0.8125rem]"
      >
        &lt;- back to the full discussion
      </.link>
      <h1
        id="discussion-title"
        class="m-0 mb-3 font-mono text-2xl leading-tight font-bold tracking-tight text-head [text-wrap:balance] sm:text-[2.125rem]"
      >
        {@post.title}
      </h1>

      <div
        :if={@live_action == :index}
        id="post-reactions"
        class="mb-3 flex flex-wrap items-center gap-2"
      >
        <span class="font-mono text-[0.8125rem] text-muted">react to the post:</span>
        <.reaction_bar counts={Map.get(@reactions, nil, [])} target="post" />
      </div>

      <p
        :if={@focus_parent}
        id="thread-context"
        class="m-0 mb-3 font-mono text-[0.8125rem] text-muted"
      >
        ↳ a reply to {@focus_parent.author}.
        <.link navigate={~p"/posts/#{@post.slug}/discuss/#{@focus_parent.id}"}>
          show the comment above it
        </.link>
      </p>

      <div class="flex flex-wrap items-center justify-between gap-x-4 border-b-2 border-dashed border-accent pb-2 font-mono text-[0.8125rem] text-muted">
        <span class="inline-flex items-center gap-3">
          <span id="comment-count">{count_label(@comment_count)}</span>
          <span :if={@live?} id="live-indicator" class="inline-flex items-center gap-1.5 text-accent">
            <span aria-hidden="true" class="size-2 rounded-full bg-accent"></span> live
          </span>
        </span>
        <span class="inline-flex gap-3">
          <button
            type="button"
            id="collapse-all"
            phx-click={collapse_all()}
            class="min-h-11 cursor-pointer text-accent underline"
          >
            collapse all
          </button>
          <button
            type="button"
            id="expand-all"
            phx-click={expand_all()}
            class="min-h-11 cursor-pointer text-accent underline"
          >
            expand all
          </button>
          <a
            :if={@live_action == :index}
            href="#comment-form"
            class="inline-flex min-h-11 items-center"
          >
            leave a comment
          </a>
        </span>
      </div>

      <p
        :if={@comment_count == 0}
        id="no-comments"
        class="py-6 font-mono text-[0.9375rem] text-muted"
      >
        no comments yet. start the discussion below.
      </p>

      <ol id="comments" phx-update="stream" class="m-0 list-none p-0">
        <.thread
          :for={{dom_id, thread} <- @streams.comments}
          id={dom_id}
          thread={thread}
          depth={0}
          ctx={
            %{
              reactions: @reactions,
              replying_to: @replying_to,
              reply_form: @reply_form,
              current_user: @current_user,
              slug: @post.slug
            }
          }
        />
      </ol>

      <section
        :if={@live_action == :index}
        aria-labelledby="new-comment-heading"
        class="mt-8 sm:mt-12"
      >
        <h2
          id="new-comment-heading"
          class="m-0 mb-4 font-mono text-base font-bold tracking-wide text-head uppercase sm:text-lg"
        >
          Leave a comment
        </h2>
        <.form for={@form} id="comment-form" phx-change="validate" phx-submit="save">
          <.commenter
            id="comment-identity"
            user={@current_user}
            field={@form[:author]}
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
          <.posting_as id="comment-posting-as" user={@current_user} field={@form[:author]} />
        </.form>
      </section>
    </Layouts.app>
    """
  end

  attr :id, :string, default: nil, doc: "the stream DOM id, for top-level threads"
  attr :thread, :map, required: true
  attr :depth, :integer, required: true
  attr :ctx, :map, required: true

  # One comment with its replies nested below it, rendered recursively.
  defp thread(assigns) do
    child_depth = assigns.depth + 1

    assigns =
      assign(assigns,
        comment: assigns.thread.comment,
        dom_id: assigns.id || "thread-#{assigns.thread.id}",
        children?: assigns.thread.children != [],
        # The phone cut-off falls inside the desktop range: those replies are
        # rendered, but hidden on phones in favour of the continue link.
        phone_cutoff?: child_depth == @phone_max_depth,
        desktop_cutoff?: child_depth >= @desktop_max_depth,
        child_indent: child_indent(child_depth)
      )

    ~H"""
    <li
      id={@dom_id}
      data-comment-id={@thread.id}
      class={[
        "thread",
        @children? && "has-replies",
        @depth == 0 && "border-b border-dashed border-rule"
      ]}
    >
      <article
        id={"comment-#{@thread.id}"}
        class={[
          "py-3 sm:py-3.5",
          @depth > 0 && "border-l border-dashed border-rule pl-2.5 sm:pl-3.5"
        ]}
      >
        <div class="thread-head flex flex-wrap items-center gap-x-2.5 gap-y-1 font-mono text-[0.8125rem]">
          <button
            :if={@children?}
            type="button"
            id={"toggle-#{@thread.id}"}
            phx-click={toggle_thread(@dom_id)}
            aria-expanded="true"
            aria-controls={"replies-#{@thread.id}"}
            class="-my-3 -ml-3 min-h-11 min-w-11 cursor-pointer font-bold text-accent"
          >
            <span class="when-open" aria-hidden="true">[-]</span>
            <span class="when-collapsed" aria-hidden="true">[+]</span>
            <span class="sr-only">{@comment.author}'s thread</span>
          </button>
          <span class="font-bold text-head">{account_mark(@comment)}{@comment.author}</span>
          <time datetime={iso8601(@comment.inserted_at)} class="text-muted">
            {posted_at(@comment.inserted_at)}
          </time>
          <span :if={@children?} class="when-collapsed text-accent">
            · {hidden_label(@thread.reply_count)}
          </span>
        </div>

        <div class="thread-body">
          <p class="m-0 mt-1 [overflow-wrap:anywhere] whitespace-pre-line">{@comment.body}</p>
          <div class="mt-2 flex flex-wrap items-center gap-1.5">
            <.reaction_bar counts={Map.get(@ctx.reactions, @thread.id, [])} target={@thread.id} />
            <button
              type="button"
              id={"reply-to-#{@thread.id}"}
              phx-click="reply"
              phx-value-id={@thread.id}
              class={add_button_class()}
            >
              reply
            </button>
          </div>

          <.form
            :if={@ctx.replying_to == @thread.id}
            for={@ctx.reply_form}
            id={"reply-form-#{@thread.id}"}
            phx-change="validate_reply"
            phx-submit="save_reply"
            class="mt-3"
          >
            <input type="hidden" name="parent_id" value={@thread.id} />
            <.commenter
              id={"reply-identity-#{@thread.id}"}
              user={@ctx.current_user}
              field={@ctx.reply_form[:author]}
            />
            <.input
              field={@ctx.reply_form[:body]}
              type="textarea"
              label={"reply to #{@comment.author}"}
              rows="3"
              phx-mounted={JS.focus()}
            />
            <div class="flex items-center gap-3">
              <.button
                id={"post-reply-#{@thread.id}"}
                variant="primary"
                phx-disable-with="posting..."
                class="inline-flex min-h-11 cursor-pointer items-center bg-accent px-4 font-mono text-sm font-bold text-on-accent hover:bg-ink hover:text-paper"
              >
                -&gt; post reply
              </.button>
              <button
                type="button"
                id={"cancel-reply-#{@thread.id}"}
                phx-click="cancel_reply"
                class="min-h-11 cursor-pointer font-mono text-sm text-accent underline"
              >
                cancel
              </button>
            </div>
            <.posting_as
              id={"reply-posting-as-#{@thread.id}"}
              user={@ctx.current_user}
              field={@ctx.reply_form[:author]}
            />
          </.form>
        </div>
      </article>

      <ol
        :if={@children? and not @desktop_cutoff?}
        id={"replies-#{@thread.id}"}
        class={[
          "thread-children m-0 list-none p-0",
          @child_indent,
          @phone_cutoff? && "hidden sm:block"
        ]}
      >
        <.thread :for={child <- @thread.children} thread={child} depth={@depth + 1} ctx={@ctx} />
      </ol>
      <.link
        :if={@children? and (@phone_cutoff? or @desktop_cutoff?)}
        id={"continue-#{@thread.id}"}
        navigate={~p"/posts/#{@ctx.slug}/discuss/#{@thread.id}"}
        class={[
          "thread-continue flex min-h-11 items-center border-l border-dashed border-rule pl-2.5 font-mono text-[0.8125rem] sm:pl-3.5",
          @phone_cutoff? && "sm:hidden"
        ]}
      >
        continue this thread ({replies_label(@thread.reply_count)}) -&gt;
      </.link>
    </li>
    """
  end

  attr :id, :string, required: true
  attr :user, :any, required: true, doc: "the signed-in user, or nil"
  attr :field, Phoenix.HTML.FormField, required: true, doc: "the author field"

  # Who a comment will be posted as, in a quiet note under the form's fields.
  # Sign-in isn't advertised: members go to /auth/sign-in themselves.
  defp commenter(%{user: nil} = assigns) do
    ~H"""
    <div id={@id}>
      <.input
        field={@field}
        type="text"
        label="name (optional)"
        autocomplete="nickname"
        maxlength="50"
      />
    </div>
    """
  end

  defp commenter(assigns) do
    ~H"""
    <div id={@id} hidden></div>
    """
  end

  attr :id, :string, required: true
  attr :user, :any, required: true
  attr :field, Phoenix.HTML.FormField, required: true

  defp posting_as(assigns) do
    assigns = assign(assigns, name: display_name(assigns.field.value))

    ~H"""
    <p id={@id} class="m-0 mt-2 font-mono text-xs text-muted">
      <%= if @user do %>
        posting as <span class="text-accent">~{@user.username}</span>
        · <.link href={~p"/auth/sign-out"} method="delete" id={"#{@id}-sign-out"}>sign out</.link>
      <% else %>
        posting as {@name}
      <% end %>
    </p>
    """
  end

  defp display_name(value) do
    case value && String.trim(value) do
      blank when blank in [nil, ""] -> Comment.default_author()
      name -> name
    end
  end

  attr :counts, :list, required: true
  attr :target, :any, required: true, doc: ~s(a comment id, or "post")

  # The reactions someone has used, then a picker with every kind.
  defp reaction_bar(assigns) do
    assigns = assign(assigns, emoji: @emoji, kinds: Reaction.kinds())

    ~H"""
    <button
      :for={%{kind: kind, count: count, mine?: mine?} <- @counts}
      type="button"
      id={"react-#{@target}-#{kind}"}
      phx-click="react"
      phx-value-target={@target}
      phx-value-kind={kind}
      aria-pressed={to_string(mine?)}
      aria-label={reaction_label(kind, count, mine?)}
      class={[
        "inline-flex min-h-9 cursor-pointer items-center gap-1 border-b-2 bg-panel px-2.5 font-mono text-sm text-ink",
        if(mine?, do: "border-accent", else: "border-transparent hover:border-rule")
      ]}
    >
      {emoji(kind)} {count}
    </button>
    <details id={"picker-#{@target}"} class="group relative">
      <summary class={[add_button_class(), "list-none [&::-webkit-details-marker]:hidden"]}>
        + react
      </summary>
      <div
        role="group"
        aria-label="pick a reaction"
        class="absolute left-0 z-10 mt-1 flex gap-1 border border-dashed border-rule bg-paper p-1"
      >
        <button
          :for={kind <- @kinds}
          type="button"
          id={"pick-#{@target}-#{kind}"}
          phx-click={JS.push("react") |> JS.remove_attribute("open", to: "#picker-#{@target}")}
          phx-value-target={@target}
          phx-value-kind={kind}
          aria-label={pick_label(kind, @counts)}
          class={[
            "min-h-11 min-w-11 cursor-pointer border-b-2 bg-panel text-xl",
            if(mine?(@counts, kind), do: "border-accent", else: "border-transparent")
          ]}
        >
          {emoji(kind)}
        </button>
      </div>
    </details>
    """
  end

  def handle_event("validate", %{"comment" => params}, socket) do
    changeset = socket |> comment_changeset(params) |> Map.put(:action, :validate)

    {:noreply,
     socket
     |> assign(body_length: String.length(params["body"] || ""))
     |> assign_form(changeset)}
  end

  def handle_event("save", %{"comment" => params}, socket) do
    case Discussions.create_comment(socket.assigns.post, params, comment_opts(socket)) do
      {:ok, _comment} ->
        # The new comment reaches this page, like every other open one, through
        # the PubSub broadcast handled in handle_info/2.
        {:noreply,
         socket
         |> assign(body_length: 0)
         |> assign_form(comment_changeset(socket))}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign_form(socket, changeset)}

      {:error, {:rate_limited, retry_ms}} ->
        # Keep what the reader wrote so they can post it once allowed.
        {:noreply,
         socket
         |> put_flash(:error, slow_down(:comment, retry_ms))
         |> assign_form(comment_changeset(socket, params))}
    end
  end

  def handle_event("reply", %{"id" => id}, socket) do
    previous = socket.assigns.replying_to

    socket =
      socket
      |> assign(replying_to: String.to_integer(id))
      |> assign_reply_form(comment_changeset(socket))

    # The form renders inside a streamed thread, so both the thread that had
    # the form and the one that gets it must be re-inserted.
    {:noreply, refresh_threads(socket, [previous, socket.assigns.replying_to])}
  end

  # Keeps the "posting as" note under a reply in step with the name typed.
  def handle_event("validate_reply", %{"parent_id" => parent_id, "reply" => params}, socket) do
    {:noreply,
     socket
     |> assign_reply_form(comment_changeset(socket, params))
     |> refresh_threads([String.to_integer(parent_id)])}
  end

  def handle_event("cancel_reply", _params, socket) do
    previous = socket.assigns.replying_to
    {:noreply, socket |> assign(replying_to: nil) |> refresh_threads([previous])}
  end

  def handle_event("save_reply", %{"parent_id" => parent_id, "reply" => params}, socket) do
    post = socket.assigns.post
    parent = Discussions.get_comment!(parent_id)

    case Discussions.create_reply(post, parent, params, comment_opts(socket)) do
      {:ok, _reply} ->
        # handle_info/2 re-inserts the thread with the new reply in it.
        {:noreply,
         socket
         |> assign(replying_to: nil)
         |> assign_reply_form(comment_changeset(socket))}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply,
         socket
         |> assign_reply_form(changeset)
         |> refresh_threads([parent.id])}

      {:error, {:rate_limited, retry_ms}} ->
        {:noreply,
         socket
         |> put_flash(:error, slow_down(:comment, retry_ms))
         |> assign_reply_form(comment_changeset(socket, params))
         |> refresh_threads([parent.id])}
    end
  end

  def handle_event("react", %{"target" => target, "kind" => kind}, socket) do
    %{post: post, reactor_id: reactor_id} = socket.assigns

    with true <- is_binary(reactor_id),
         {:ok, kind} <- Map.fetch(@kinds_by_name, kind),
         {:ok, target} <- reaction_target(post, target),
         # The new counts arrive through the broadcast, like everyone else's.
         {:ok, _} <-
           Discussions.toggle_reaction(target, reactor_id, kind,
             rate_key: socket.assigns.rate_key
           ) do
      {:noreply, socket}
    else
      {:error, {:rate_limited, retry_ms}} ->
        {:noreply, put_flash(socket, :error, slow_down(:reaction, retry_ms))}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_info({:comment_created, comment}, socket) do
    {:noreply,
     socket
     |> update(:comment_count, &(&1 + 1))
     |> refresh_threads([comment.id])}
  end

  def handle_info({:reactions_changed, comment_id}, socket) do
    %{post: post, reactor_id: reactor_id} = socket.assigns

    socket = assign(socket, reactions: Discussions.reaction_counts(post, reactor_id))

    # Post reactions sit outside the stream and re-render from the assign.
    {:noreply, if(comment_id, do: refresh_threads(socket, [comment_id]), else: socket)}
  end

  defp slow_down(:comment, ms), do: "slow down: you can comment again #{wait(ms)}."
  defp slow_down(:reaction, ms), do: "slow down: you can react again #{wait(ms)}."

  @minute :timer.minutes(1)

  defp wait(ms) when ms <= @minute, do: "in #{max(div(ms, 1000), 1)} seconds"
  defp wait(ms), do: "in #{div(ms + @minute - 1, @minute)} minutes"

  defp reaction_target(post, "post"), do: {:ok, post}

  defp reaction_target(post, id) do
    with {id, ""} <- Integer.parse(id),
         %Comment{} = comment <- Blog.Repo.get(Comment, id),
         true <- comment.post_id == post.id do
      {:ok, comment}
    else
      _ -> :error
    end
  end

  # Re-inserts the stream items that contain the given comments: their
  # top-level threads on :index, or the focused thread on :thread.
  defp refresh_threads(socket, comment_ids) do
    threads = Discussions.build_threads(Discussions.list_comments(socket.assigns.post))

    items =
      case socket.assigns.focus do
        nil ->
          for id <- comment_ids,
              id,
              thread <- List.wrap(Discussions.top_thread_of(threads, id)),
              do: thread

        focus_id ->
          focus = Discussions.find_thread(threads, focus_id)

          if focus && Enum.any?(comment_ids, &(&1 && Discussions.find_thread([focus], &1))),
            do: [focus],
            else: []
      end

    items
    |> Enum.uniq_by(& &1.id)
    |> Enum.reduce(socket, &stream_insert(&2, :comments, &1))
  end

  defp toggle_thread(dom_id) do
    JS.toggle_class("collapsed", to: "##{dom_id}")
    |> JS.toggle_attribute({"aria-expanded", "true", "false"})
  end

  # Folds every top-level thread down to its first comment.
  defp collapse_all do
    JS.add_class("collapsed", to: "#comments > .has-replies")
    |> JS.set_attribute({"aria-expanded", "false"},
      to: "#comments > .has-replies > article .thread-head > button"
    )
  end

  defp expand_all do
    JS.remove_class("collapsed", to: "#comments .thread")
    |> JS.set_attribute({"aria-expanded", "true"}, to: "#comments .thread-head > button")
  end

  # Replies indent until the cap for each screen size, then stay level.
  defp child_indent(depth) when depth <= @phone_indent_cap, do: "pl-3 sm:pl-[22px]"
  defp child_indent(depth) when depth <= @desktop_indent_cap, do: "sm:pl-[22px]"
  defp child_indent(_depth), do: nil

  defp add_button_class do
    "inline-flex min-h-9 cursor-pointer items-center border border-dashed border-rule px-2.5 font-mono text-[0.8125rem] text-accent hover:border-accent"
  end

  defp emoji(kind), do: elem(@emoji[kind], 0)

  defp reaction_label(kind, count, mine?) do
    "#{elem(@emoji[kind], 1)}, #{count}" <> if(mine?, do: ", including yours", else: "")
  end

  defp pick_label(kind, counts) do
    if(mine?(counts, kind), do: "remove ", else: "add ") <> elem(@emoji[kind], 1)
  end

  defp mine?(counts, kind), do: Enum.any?(counts, &(&1.kind == kind and &1.mine?))

  # The changeset for the comment forms: the signed-in user's, or anonymous.
  defp comment_changeset(socket, params \\ %{}) do
    Discussions.change_comment(%Comment{}, params, socket.assigns.current_user)
  end

  defp comment_opts(socket) do
    [user: socket.assigns.current_user, rate_key: socket.assigns.rate_key]
  end

  defp assign_form(socket, changeset), do: assign(socket, form: to_form(changeset))

  # A distinct name gives the reply fields their own ids and params key, apart
  # from the main comment form's.
  defp assign_reply_form(socket, changeset),
    do: assign(socket, reply_form: to_form(changeset, as: "reply"))

  defp body_max, do: @body_max

  defp count_label(1), do: "1 comment"
  defp count_label(n), do: "#{n} comments"

  # "~" before the names of comments by signed-in users, with text for screen
  # readers. Built in code so no template whitespace gets between it and the
  # name.
  defp account_mark(%{user_id: nil}), do: nil

  defp account_mark(_comment) do
    Phoenix.HTML.raw(
      ~s(<span class="text-accent" title="signed in with a coltco account">~<span class="sr-only">coltco account:</span></span>)
    )
  end

  defp replies_label(1), do: "1 reply"
  defp replies_label(n), do: "#{n} replies"

  defp hidden_label(n), do: replies_label(n) <> " hidden"

  # Comment timestamps are naive UTC.
  defp iso8601(naive), do: NaiveDateTime.to_iso8601(naive) <> "Z"
  defp posted_at(naive), do: Calendar.strftime(naive, "%Y-%m-%d %H:%M UTC")
end
