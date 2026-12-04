defmodule BlogWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use BlogWeb, :html

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  # The static pages inline their CSS so the whole page arrives in one response.
  # The files are read and lightly minified at compile time; @external_resource
  # recompiles this module whenever either file changes.
  @static_css_paths Enum.map(
                      ["theme.css", "prose.css", "static.css", "nav.css"],
                      &Path.expand("../../../assets/css/#{&1}", __DIR__)
                    )

  for path <- @static_css_paths, do: @external_resource(path)

  @static_css @static_css_paths
              |> Enum.map_join("\n", &File.read!/1)
              |> String.replace(~r{/\*.*?\*/}s, "")
              |> String.replace(~r/\s+/, " ")
              |> String.replace(~r/\s*([{};,>])\s*/, "\\1")
              |> String.replace(~r/:\s+/, ":")
              |> String.replace(";}", "}")
              |> String.trim()

  @doc """
  The minified CSS inlined into every static page.
  """
  @spec static_css() :: String.t()
  def static_css, do: @static_css

  @doc """
  Emits the inlined `<style>` tag for the static root layout.

  HEEx does not interpolate inside `<style>`, so the whole tag is emitted raw.
  """
  def static_styles(assigns) do
    ~H"""
    {Phoenix.HTML.raw("<style>" <> static_css() <> "</style>")}
    """
  end

  @doc """
  Emits a JSON-LD block. `escape: :html_safe` keeps a `</script>` inside any
  string value from closing the tag early.
  """
  attr :data, :map, required: true

  def json_ld(assigns) do
    ~H"""
    {Phoenix.HTML.raw(
      ~s(<script type="application/ld+json">) <>
        Jason.encode!(@data, escape: :html_safe) <> "</script>"
    )}
    """
  end

  # Read at compile time: Mix recompiles the project when mix.exs changes.
  @version Mix.Project.config()[:version]

  @doc """
  The running release's version, from mix.exs.
  """
  @spec version() :: String.t()
  def version, do: @version

  @doc """
  The `<title>` text for static pages.
  """
  @spec static_title(String.t() | nil) :: String.t()
  def static_title(nil), do: "coltco"
  def static_title(title), do: title <> " · coltco"

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://hexdocs.pm/phoenix/scopes.html)"

  attr :nav, :atom, default: nil, doc: "the nav item to mark as the current page"
  attr :current_user, :any, default: nil, doc: "the signed-in user, if any"
  attr :current_path, :string, default: "/", doc: "where sign-in returns to"
  attr :wide, :boolean, default: false, doc: "use the wide container, for tools like the editor"

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <header class="border-b-[3px] border-accent">
      <div class={[
        "mx-auto flex flex-wrap items-center justify-between gap-4 px-4 py-1.5 font-mono text-[0.9375rem] sm:px-5",
        if(@wide, do: "max-w-[76rem]", else: "max-w-[44rem]")
      ]}>
        <a href={~p"/"} class="inline-flex min-h-11 items-center font-bold text-ink no-underline">
          <span class="text-accent">~/</span>coltco
        </a>
        <nav aria-label="Site" class="site-nav flex gap-3">
          <.nav_link href={~p"/"} current={@nav == :posts}>posts/</.nav_link>
          <.nav_link href={~p"/about"} current={@nav == :about}>about/</.nav_link>
          <.account_nav current_user={@current_user} return_to={@current_path} />
        </nav>
      </div>
    </header>

    <main class={[
      "mx-auto px-4 pt-8 pb-10 sm:px-5 sm:pt-14 sm:pb-16",
      if(@wide, do: "max-w-[76rem]", else: "max-w-[44rem]")
    ]}>
      {render_slot(@inner_block)}
    </main>

    <.site_footer class={[
      "mx-auto px-4 sm:px-5",
      if(@wide, do: "max-w-[76rem]", else: "max-w-[44rem]")
    ]} />

    <.flash_group flash={@flash} />
    """
  end

  attr :current_user, :any, required: true
  attr :return_to, :string, required: true

  @doc """
  The header's account links: `signin/` for readers, or the member's name and
  `signout/`. Shared by both layouts, styled by nav.css. `signout/` opens a
  confirmation page rather than signing out directly, because signing out is
  a DELETE with a CSRF token, and the static pages have neither JavaScript nor
  a token to send.
  """
  def account_nav(assigns) do
    ~H"""
    <span class="nav-divider" aria-hidden="true"></span>
    <%= if @current_user do %>
      <span class="nav-member" id="nav-member"><span>~</span>{@current_user.username}</span>
      <a class="nav-quiet" id="nav-sign-out" href={~p"/auth/sign-out"}>signout/</a>
    <% else %>
      <a class="nav-quiet" id="nav-sign-in" href={~p"/auth/sign-in?#{[state: @return_to]}"}>
        signin/
      </a>
    <% end %>
    """
  end

  attr :class, :any, required: true, doc: "classes for the inner row, which sets its width"

  @doc """
  The footer: the copyright notice, then the RSS feed and the running
  version, linked to its release notes. Shared by both layouts, styled by
  nav.css.
  """
  def site_footer(assigns) do
    assigns = assign(assigns, version: version(), year: Date.utc_today().year)

    ~H"""
    <footer class="site-footer" id="site-footer">
      <div class={["site-footer-row", @class]}>
        <small id="site-copyright">
          © {@year} Austin Colt.<span class="footer-rights"> All rights reserved.</span>
        </small>
        <span class="footer-links">
          <a id="footer-rss" href={~p"/rss.xml"}>rss/</a>
          <a
            id="site-version"
            href={"https://forge.coltco.net/austin/blog/releases/tag/v#{@version}"}
            title="release notes"
          >
            v{@version}
          </a>
        </span>
      </div>
    </footer>
    """
  end

  attr :href, :string, required: true
  attr :current, :boolean, default: false
  slot :inner_block, required: true

  defp nav_link(assigns) do
    ~H"""
    <a
      href={@href}
      aria-current={@current && "page"}
      class={[
        "inline-flex min-h-11 items-center",
        @current && "font-bold text-ink no-underline"
      ]}
    >
      {render_slot(@inner_block)}
    </a>
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={show(".phx-client-error #client-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={show(".phx-server-error #server-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end
end
