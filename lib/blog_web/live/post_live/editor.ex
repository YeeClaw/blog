defmodule BlogWeb.PostLive.Editor do
  use BlogWeb, :live_view
  alias Blog.Posts
  alias Blog.Posts.Post

  def mount(%{"id" => id}, _session, socket) do
    post = Posts.get_post!(id)
    {:ok, assign(socket, post: post, form: to_form(Posts.change_post(post)))}
  end

  def mount(%{}, _session, socket) do
    post = %Post{}
    {:ok, assign(socket, post: post, form: to_form(Posts.change_post(post)))}
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_user={@current_user} current_path={@current_path} wide>
      <.form for={@form} id="post-form" phx-change="validate" phx-submit="save">
        <div class="mb-6 flex flex-wrap items-center justify-between gap-4 border-b-2 border-dashed border-accent pb-4">
          <div>
            <p class="m-0 font-mono text-[0.8125rem] break-all text-muted">
              {path_line(@live_action, @post)}
            </p>
            <h1 class="m-0 font-mono text-2xl leading-tight font-bold text-head">
              {heading(@live_action, @post)}
            </h1>
          </div>
          <div class="flex flex-wrap items-center gap-5 font-mono text-sm">
            <span id="post-status" class="text-muted">{status_line(@post)}</span>
            <button
              :if={@live_action == :edit and Posts.status(@post) != :published}
              type="button"
              id="publish-now"
              phx-click="publish_now"
              class="inline-flex min-h-11 cursor-pointer items-center text-accent underline"
            >
              publish now
            </button>
            <button
              :if={@live_action == :edit and @post.published_at}
              type="button"
              id="unpublish"
              phx-click="unpublish"
              class="inline-flex min-h-11 cursor-pointer items-center text-accent underline"
            >
              {if Posts.status(@post) == :scheduled, do: "cancel schedule", else: "unpublish"}
            </button>
            <.link
              :if={@live_action == :edit}
              id="view-post"
              href={view_path(@post)}
              class="inline-flex min-h-11 items-center"
            >
              {if Post.about?(@post), do: "view page", else: "view post"}
            </.link>
            <.button id="save-post" variant="primary" phx-disable-with="saving...">
              -&gt; save
            </.button>
          </div>
        </div>

        <div class="grid gap-x-5 sm:grid-cols-2">
          <%!-- The about page's title and slug are fixed: it's always "about/" at /about. --%>
          <.input
            :if={!Post.about?(@post)}
            field={@form[:title]}
            type="text"
            label="title"
            class={[title_class(), "min-h-12"]}
          />

          <.input
            :if={@live_action == :edit and !Post.about?(@post)}
            field={@form[:slug]}
            type="text"
            label="slug"
          />

          <div :if={@live_action == :new} id="slug-preview" class="mb-5">
            <span class="mb-1.5 block font-mono text-[0.8125rem] text-muted">url</span>
            <p class="m-0 flex min-h-12 items-center border-b-2 border-dashed border-rule px-3 font-mono text-base break-all">
              /posts/{@form[:slug].value}
            </p>
            <p
              :for={error <- @form[:slug].errors}
              class="mt-1.5 font-mono text-[0.8125rem] text-error"
            >
              ! {translate_error(error)}
            </p>
          </div>
        </div>

        <div class="grid gap-x-5 sm:grid-cols-2">
          <div>
            <.input field={@form[:published_at]} type="datetime-local" label="publish at (UTC)" />
            <p class="-mt-3 mb-5 font-mono text-[0.8125rem] text-muted">
              empty: a draft. a future time: scheduled, hidden until then.
            </p>
          </div>
        </div>

        <.input field={@form[:body]} type="textarea" label="body.md" rows="22" />
      </.form>

      <div
        :if={@live_action == :edit and !Post.about?(@post)}
        class="mt-10 flex flex-wrap items-center gap-x-4 gap-y-1 border-t border-dashed border-rule pt-5 font-mono text-sm"
      >
        <button
          type="button"
          id="delete-post"
          phx-click="delete"
          data-confirm={"Delete “#{@post.title}” and its discussion? This can't be undone."}
          class="inline-flex min-h-11 cursor-pointer items-center text-error underline"
        >
          delete post
        </button>
        <span class="text-muted">removes the post, its comments and its reactions.</span>
      </div>
    </Layouts.app>
    """
  end

  defp title_class,
    do:
      "w-full border-0 border-b-2 border-accent bg-panel px-3 font-mono text-base font-bold text-ink focus:outline-none"

  defp status_line(post) do
    case Posts.status(post) do
      :draft -> "draft"
      :scheduled -> "scheduled for #{format_time(post.published_at)}"
      :published -> "published #{format_time(post.published_at)}"
    end
  end

  defp format_time(at), do: Calendar.strftime(at, "%Y-%m-%d %H:%M UTC")

  defp heading(:new, _post), do: "new post"
  defp heading(:edit, post), do: if(Post.about?(post), do: "edit about page", else: "edit post")

  defp view_path(post), do: if(Post.about?(post), do: ~p"/about", else: ~p"/posts/#{post.slug}")

  defp path_line(:new, _post), do: "posts/new"

  defp path_line(:edit, post),
    do: if(Post.about?(post), do: "about/edit", else: "posts/#{post.slug}/edit")

  def handle_event("validate", %{"post" => post_params}, socket) do
    changeset = Posts.change_post(socket.assigns.post, post_params)

    new_socket =
      socket
      |> assign(form: to_form(changeset, action: :validate))
      |> clear_flash()

    {:noreply, new_socket}
  end

  def handle_event("save", %{"post" => post_params}, socket) do
    updated_state = save_post(socket, socket.assigns.live_action, post_params)
    {:noreply, updated_state}
  end

  # Publishing keeps any unsaved edits in the form: it saves them together
  # with the new publish time.
  def handle_event("publish_now", _params, socket) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    {:noreply, save_post(socket, :edit, form_params(socket, %{"published_at" => now}))}
  end

  def handle_event("unpublish", _params, socket) do
    {:noreply, save_post(socket, :edit, form_params(socket, %{"published_at" => nil}))}
  end

  # The about page can't be deleted: /about always needs its post.
  def handle_event("delete", _params, %{assigns: %{post: %Post{slug: ".about"}}} = socket) do
    {:noreply, put_flash(socket, :error, "The about page can't be deleted")}
  end

  def handle_event("delete", _params, socket) do
    {:ok, post} = Posts.delete_post(socket.assigns.post)

    {:noreply,
     socket
     |> put_flash(:info, "Deleted “#{post.title}”")
     |> push_navigate(to: ~p"/")}
  end

  defp form_params(socket, overrides), do: Map.merge(socket.assigns.form.params, overrides)

  defp save_post(socket, :new, post_params) do
    case Posts.create_post(post_params) do
      {:ok, post} ->
        socket
        |> put_flash(:info, "Post created")
        |> push_navigate(to: ~p"/posts/#{post.id}/edit")

      {:error, changeset} ->
        socket
        |> put_flash(:error, "Unable to create post")
        |> assign(form: to_form(changeset))
    end
  end

  defp save_post(socket, :edit, post_params) do
    case Posts.update_post(socket.assigns.post, post_params) do
      {:ok, post} ->
        socket
        |> put_flash(:info, "Successfully updated post")
        |> assign(post: post, form: to_form(Posts.change_post(post)))

      {:error, changeset} ->
        socket
        |> put_flash(:error, "Unable to update post")
        |> assign(form: to_form(changeset))
    end
  end
end
