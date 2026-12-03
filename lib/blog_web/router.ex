defmodule BlogWeb.Router do
  use BlogWeb, :router

  import BlogWeb.UserAuth, only: [fetch_current_user: 2]

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {BlogWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :put_reactor_id
    plug :fetch_current_user
    plug BlogWeb.Analytics
  end

  # Static reader pages: no session, no CSRF token and no JavaScript, so the
  # page fits the 14kb first round trip and can be cached.
  pipeline :static do
    plug :accepts, ["html"]
    # Read-only: the session is read so an admin can preview a draft, but
    # nothing here writes it, so these pages never set a cookie.
    plug :fetch_session
    plug :fetch_current_user
    plug BlogWeb.Analytics
    plug :put_root_layout, html: {BlogWeb.Layouts, :static_root}
    plug :put_secure_browser_headers
  end

  # Machine-readable files for crawlers and feed readers. No `accepts` plug:
  # crawlers send all sorts of Accept headers, and each response sets its own type.
  pipeline :feeds do
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", BlogWeb do
    pipe_through :browser

    live_session :admin, on_mount: [{BlogWeb.UserAuth, :require_admin}] do
      live "/posts/new", PostLive.Editor, :new
      live "/posts/:id/edit", PostLive.Editor, :edit
    end

    live_session :public,
      on_mount: [{BlogWeb.UserAuth, :mount_current_user}, {BlogWeb.Analytics, :track_navigation}] do
      # The posts list is the home page; "/posts" stays as an alias for old links.
      live "/", PostLive.Index, :index
      live "/posts", PostLive.Index, :index
      live "/posts/:slug/discuss", DiscussionLive, :index
      live "/posts/:slug/discuss/:comment_id", DiscussionLive, :thread
    end

    get "/auth/sign-in", AuthController, :sign_in
    get "/auth/callback", AuthController, :callback
    get "/auth/sign-out", AuthController, :confirm_sign_out
    delete "/auth/sign-out", AuthController, :sign_out
  end

  # Defined after the live routes so "/posts/new" is matched before "/posts/:slug".
  scope "/", BlogWeb do
    pipe_through :static

    get "/about", PageController, :about
    get "/posts/:slug", PostController, :show
  end

  scope "/", BlogWeb do
    pipe_through :feeds

    get "/robots.txt", FeedController, :robots
    get "/sitemap.xml", FeedController, :sitemap
    get "/feed.xml", FeedController, :atom
    get "/rss.xml", FeedController, :rss
  end

  # Gives each browser a random id in its signed session cookie, which
  # reactions use to tell readers apart. See Blog.Discussions.Reaction.
  defp put_reactor_id(conn, _opts) do
    if get_session(conn, "reactor_id") do
      conn
    else
      put_session(
        conn,
        "reactor_id",
        Base.url_encode64(:crypto.strong_rand_bytes(16), padding: false)
      )
    end
  end

  # Other scopes may use custom stacks.
  # scope "/api", BlogWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:blog, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: BlogWeb.Telemetry
      # Signs in as any username without Authentik, for local development.
      get "/sign-in-as/:username", BlogWeb.DevAuthController, :sign_in_as
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
