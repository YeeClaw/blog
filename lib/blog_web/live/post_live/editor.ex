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
              {if @live_action == :new, do: "new post", else: "edit post"}
            </h1>
          </div>
          <div class="flex flex-wrap items-center gap-5 font-mono text-sm">
            <span class="text-muted">{if @post.published_at, do: "published", else: "draft"}</span>
            <.link
              :if={@live_action == :edit}
              id="view-post"
              href={~p"/posts/#{@post.slug}"}
              class="inline-flex min-h-11 items-center"
            >
              view post
            </.link>
            <.button id="save-post" variant="primary" phx-disable-with="saving...">
              -&gt; save
            </.button>
          </div>
        </div>

        <div class="grid gap-x-5 sm:grid-cols-2">
          <.input field={@form[:title]} type="text" label="title" class={[title_class(), "min-h-12"]} />

          <.input :if={@live_action == :edit} field={@form[:slug]} type="text" label="slug" />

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

        <.input field={@form[:body]} type="textarea" label="body.md" rows="22" />
      </.form>
    </Layouts.app>
    """
  end

  defp title_class,
    do:
      "w-full border-0 border-b-2 border-accent bg-panel px-3 font-mono text-base font-bold text-ink focus:outline-none"

  defp path_line(:new, _post), do: "posts/new"
  defp path_line(:edit, post), do: "posts/#{post.slug}/edit"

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
