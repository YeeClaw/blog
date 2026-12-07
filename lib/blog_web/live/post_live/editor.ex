defmodule BlogWeb.PostLive.Editor do
  use BlogWeb, :live_view
  alias Blog.Markdown
  alias Blog.Posts
  alias Blog.Posts.Post
  alias Blog.Posts.Tag
  alias BlogWeb.PageBudget

  # Autosave fires after this long without a change. Tests set it high and
  # trigger autosaves by hand (see handle_info/2).
  defp autosave_delay, do: Application.get_env(:blog, :autosave_delay_ms, 5_000)

  def mount(%{"id" => id}, _session, socket) do
    post = Posts.get_post!(id)
    changeset = Posts.change_post(post)

    {:ok,
     socket
     |> assign(post: post, form: to_form(changeset))
     |> assign_budget(changeset)
     |> reset_autosave()}
  end

  def mount(%{}, _session, socket) do
    post = %Post{tags: []}
    changeset = Posts.change_post(post)

    {:ok,
     socket
     |> assign(post: post, form: to_form(changeset))
     |> assign_budget(changeset)
     |> reset_autosave()}
  end

  # edit_seq counts changes; each autosave timer carries the count it was set
  # at, so only the timer from the latest change saves.
  defp reset_autosave(socket), do: assign(socket, edit_seq: 0, dirty?: false, saved_at: nil)

  # The page as it would be published from the form right now: its size
  # against the budgets, and the art the preview plays. Tags come from the
  # form's tag list, since they only become records on save.
  defp assign_budget(socket, changeset) do
    post = Ecto.Changeset.apply_changes(changeset)
    tags = post.tag_list |> Tag.parse_list() |> Enum.map(&%Tag{name: &1})

    assign(socket,
      art: Blog.Art.get(post.art),
      budget: if(!Post.about?(post), do: PageBudget.measure(%{post | tags: tags}))
    )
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
            <span
              :if={@live_action == :edit}
              id="autosave-status"
              class={[
                "text-xs",
                if(@form.errors != [] and @dirty?, do: "text-error", else: "text-muted")
              ]}
            >
              {autosave_line(@post, @dirty?, @saved_at, @form)}
            </span>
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

          <%!-- A published post's slug is its public URL, so it locks on publish. --%>
          <.input
            :if={@live_action == :edit and !Post.about?(@post) and !published?(@post)}
            field={@form[:slug]}
            type="text"
            label="slug"
          />
          <div
            :if={@live_action == :edit and !Post.about?(@post) and published?(@post)}
            id="slug-locked"
            class="mb-5"
          >
            <span class="mb-1.5 block font-mono text-[0.8125rem] text-muted">slug</span>
            <p class="m-0 flex min-h-12 items-center border-b-2 border-dashed border-rule px-3 font-mono text-base break-all">
              {@post.slug}
            </p>
            <p class="mt-1.5 font-mono text-[0.8125rem] text-muted">
              locked while published: links point here. unpublish to change it.
            </p>
          </div>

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

        <div class="grid gap-x-5 sm:grid-cols-2 lg:grid-cols-3">
          <div>
            <.input field={@form[:published_at]} type="datetime-local" label="publish at (UTC)" />
            <p class="-mt-3 mb-5 font-mono text-[0.8125rem] text-muted">
              empty: a draft. a future time: scheduled, hidden until then.
            </p>
          </div>
          <div :if={!Post.about?(@post)}>
            <.input
              field={@form[:tag_list]}
              type="text"
              label="tags"
              placeholder="elixir, live view"
              autocomplete="off"
              phx-debounce="300"
            />
            <p id="tags-hint" class="-mt-3 mb-5 font-mono text-[0.8125rem] text-muted">
              comma-separated. saved lowercase with hyphens: "Live View" is live-view.
            </p>
          </div>
          <div :if={!Post.about?(@post)}>
            <.input
              field={@form[:art]}
              type="select"
              label="ascii art"
              prompt="none"
              options={Blog.Art.grouped_options()}
            />
            <p id="art-hint" class="-mt-3 mb-5 font-mono text-[0.8125rem] text-muted">
              <%= if @art do %>
                {@art.note}. plays at the end of the post.
              <% else %>
                an animated piece at the end of the post. none loads no script.
              <% end %>
            </p>
          </div>
        </div>

        <.page_budget :if={@budget} budget={@budget} art={@art} />

        <%!-- The preview sits beside the Markdown on wide screens and below it on
             narrow ones. Its h-0 + min-h-full lets the textarea set the row's
             height, so a long preview scrolls instead of stretching the row. --%>
        <div class="grid gap-x-5 lg:grid-cols-2">
          <div>
            <.input
              field={@form[:body]}
              type="textarea"
              label="body.md"
              rows="22"
              phx-debounce="300"
              phx-hook=".TabIndent"
            />
            <p id="tab-hint" class="-mt-3 mb-0 font-mono text-[0.8125rem] text-muted">
              tab indents. esc, then tab, moves on.
            </p>
          </div>

          <section
            aria-labelledby="preview-label"
            class="mt-5 flex flex-col lg:mt-0 lg:h-0 lg:min-h-full"
          >
            <span id="preview-label" class="mb-1.5 block font-mono text-[0.8125rem] text-muted">
              preview
            </span>
            <div
              id="post-preview"
              class="prose min-h-40 flex-1 overflow-y-auto border-2 border-dashed border-rule px-5 py-4"
            >
              <h1
                :if={!Post.about?(@post) and present?(@form[:title].value)}
                id="preview-title"
                class="mt-0 mb-6 text-[2.125rem] leading-tight tracking-tight"
              >
                {@form[:title].value}
              </h1>
              <%= if present?(@form[:body].value) do %>
                {raw(Markdown.to_html(@form[:body].value))}
              <% else %>
                <p id="preview-empty" class="font-mono text-sm text-muted">nothing to preview yet.</p>
              <% end %>
              <%!-- Keyed by piece, so picking another one mounts a fresh hook. --%>
              <figure
                :if={@art}
                id="preview-art"
                class="art"
                style={"--cols: #{@art.cols}; --rows: #{@art.rows}"}
              >
                <pre
                  id={"preview-art-#{@art.name}"}
                  class="ascii"
                  phx-hook=".AsciiArt"
                  phx-update="ignore"
                  data-ascii-piece={@art.name}
                  data-ascii-manual
                  data-module={~p"/assets/js/art.js"}
                  role="img"
                  aria-label={@art.note}
                ></pre>
              </figure>
            </div>
          </section>
        </div>
      </.form>

      <%!-- Tab types a tab in the Markdown, where indentation matters. Escape
           hands Tab back to the browser for the next press, so keyboard users
           can still leave the field; Shift+Tab always moves back. --%>
      <script :type={Phoenix.LiveView.ColocatedHook} name=".TabIndent">
        export default {
          mounted() {
            this.released = false
            this.el.addEventListener("keydown", e => {
              if (e.key === "Escape") { this.released = true; return }
              if (e.key !== "Tab") { this.released = false; return }
              if (e.shiftKey || e.ctrlKey || e.altKey || e.metaKey) return
              if (this.released) { this.released = false; return }

              e.preventDefault()
              // insertText keeps the browser's undo history and fires "input"
              // itself; setRangeText is the fallback where it's unsupported.
              if (!document.execCommand("insertText", false, "\t")) {
                this.el.setRangeText("\t", this.el.selectionStart, this.el.selectionEnd, "end")
                this.el.dispatchEvent(new Event("input", {bubbles: true}))
              }
            })
          }
        }
      </script>

      <%!-- Plays the preview's piece with the same art.js the post page loads,
           imported when needed so the editor's app.js doesn't carry the pieces. --%>
      <script :type={Phoenix.LiveView.ColocatedHook} name=".AsciiArt">
        export default {
          mounted() {
            this.gone = false
            import(this.el.dataset.module)
              .then(({ play }) => play(this.el))
              .then(stop => { if (this.gone) stop(); else this.stop = stop })
          },
          destroyed() {
            this.gone = true
            if (this.stop) this.stop()
          }
        }
      </script>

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

  attr :budget, :map, required: true
  attr :art, :map, default: nil

  defp page_budget(assigns) do
    ~H"""
    <section
      id="page-budget"
      aria-labelledby="budget-label"
      class="mb-6 border-y border-dashed border-rule py-3 font-mono text-[0.8125rem]"
    >
      <h2 id="budget-label" class="m-0 mb-2 text-[0.8125rem] font-normal text-muted">
        published size, gzipped
      </h2>
      <.budget_bar
        id="budget-first"
        label="first round trip"
        used={@budget.html}
        limit={@budget.first_round_trip}
        note="the html: what paints before anything else loads"
      />
      <.budget_bar
        id="budget-total"
        label="two round trips"
        used={@budget.total}
        limit={@budget.two_round_trips}
        note={
          cond do
            is_nil(@budget.total) -> "art size unknown: run mix esbuild art"
            @art -> "html + art.js + #{@art.name} (#{kb(@budget.art)} KB)"
            true -> "html only: no art, no script"
          end
        }
      />
    </section>
    """
  end

  attr :id, :string, required: true
  attr :label, :string, required: true
  attr :used, :integer, default: nil
  attr :limit, :integer, required: true
  attr :note, :string, required: true

  defp budget_bar(assigns) do
    assigns =
      assign(assigns,
        over?: is_integer(assigns.used) and assigns.used > assigns.limit,
        percent: min(100, round((assigns.used || 0) * 100 / assigns.limit))
      )

    ~H"""
    <div id={@id} class="py-1" data-over={to_string(@over?)}>
      <div class="grid grid-cols-[1fr_auto] items-center gap-x-3 gap-y-1 sm:grid-cols-[9rem_1fr_9rem]">
        <span class="text-ink">{@label}</span>
        <div
          role="meter"
          aria-label={@label}
          aria-valuemin="0"
          aria-valuemax={@limit}
          aria-valuenow={@used || 0}
          class="order-last col-span-2 h-2 bg-panel sm:order-none sm:col-span-1"
        >
          <div
            class={[
              "h-full transition-[width] duration-300 ease-out",
              if(@over?, do: "bg-error", else: "bg-accent")
            ]}
            style={"width: #{@percent}%"}
          >
          </div>
        </div>
        <span class={[
          "text-right tabular-nums",
          if(@over?, do: "font-bold text-error", else: "text-ink")
        ]}>
          {if @used, do: kb(@used), else: "?"} / {kb(@limit)} KB
        </span>
      </div>
      <p class={["m-0 mt-0.5 text-xs", if(@over?, do: "text-error", else: "text-muted")]}>
        <%= if @over? do %>
          over by {kb(@used - @limit)} KB. it still publishes; readers wait longer.
        <% else %>
          {@note}
        <% end %>
      </p>
    </div>
    """
  end

  # Kilobytes as the budgets count them: 1 KB = 1000 bytes.
  defp kb(bytes), do: :erlang.float_to_binary(bytes / 1000, decimals: 1)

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

  defp present?(value), do: is_binary(value) and String.trim(value) != ""

  defp format_time(at), do: Calendar.strftime(at, "%Y-%m-%d %H:%M UTC")

  defp published?(post), do: Posts.status(post) == :published

  # Drafts and scheduled posts autosave. A published post doesn't: its edits
  # would reach readers half-written, so it keeps an explicit save.
  defp autosaves?(socket),
    do: socket.assigns.live_action == :edit and not published?(socket.assigns.post)

  defp autosave_line(post, dirty?, saved_at, form) do
    cond do
      dirty? and published?(post) -> "unsaved changes: save to update the live post"
      dirty? and form.errors != [] -> "not saved: fix the errors"
      dirty? -> "unsaved changes"
      saved_at -> "saved #{Calendar.strftime(saved_at, "%H:%M:%S")} UTC"
      true -> ""
    end
  end

  defp heading(:new, _post), do: "new post"
  defp heading(:edit, post), do: if(Post.about?(post), do: "edit about page", else: "edit post")

  defp view_path(post), do: if(Post.about?(post), do: ~p"/about", else: ~p"/posts/#{post.slug}")

  defp path_line(:new, _post), do: "posts/new"

  defp path_line(:edit, post),
    do: if(Post.about?(post), do: "about/edit", else: "posts/#{post.slug}/edit")

  def handle_event("validate", %{"post" => post_params}, socket) do
    changeset = Posts.change_post(socket.assigns.post, post_params)
    seq = socket.assigns.edit_seq + 1

    if autosaves?(socket),
      do: Process.send_after(self(), {:autosave, seq}, autosave_delay())

    {:noreply,
     socket
     |> assign_budget(changeset)
     |> assign(
       form: to_form(changeset, action: :validate),
       edit_seq: seq,
       # Ecto drops a required field's blank change and records an error
       # instead, so an invalid form counts as changed: the saved post is valid.
       dirty?: changeset.changes != %{} or not changeset.valid?
     )
     |> clear_flash()}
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

  # A timer from an earlier change finds a newer edit_seq and does nothing.
  def handle_info({:autosave, seq}, %{assigns: %{edit_seq: seq, dirty?: true}} = socket) do
    {:noreply, if(autosaves?(socket), do: autosave(socket), else: socket)}
  end

  def handle_info({:autosave, _seq}, socket), do: {:noreply, socket}

  # Saves everything but the publish time: a half-typed date mustn't publish
  # or schedule the post. A pending publish time stays in the form, unsaved,
  # for an explicit save.
  defp autosave(socket) do
    params = socket.assigns.form.params

    case Posts.update_post(socket.assigns.post, Map.delete(params, "published_at")) do
      {:ok, post} ->
        changeset = Posts.change_post(post, params)

        socket
        |> assign_budget(changeset)
        |> assign(
          post: post,
          form: to_form(changeset),
          dirty?: changeset.changes != %{},
          saved_at: DateTime.utc_now()
        )

      {:error, _changeset} ->
        # The form already shows the errors from validation.
        socket
    end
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
        |> assign_budget(Posts.change_post(post))
        |> assign(
          post: post,
          form: to_form(Posts.change_post(post)),
          dirty?: false,
          saved_at: DateTime.utc_now()
        )

      {:error, changeset} ->
        socket
        |> put_flash(:error, "Unable to update post")
        |> assign(form: to_form(changeset))
    end
  end
end
