defmodule BlogWeb.UserAuth do
  @moduledoc """
  Who is signed in, for controllers (`fetch_current_user/2`) and LiveViews
  (`on_mount/4`).

  Signing in stores the user's id and the time in the signed session cookie.
  A sign-in lasts 30 days; after that the reader is treated as
  signed out and signs in through Authentik again, which also refreshes
  their admin rights.
  """
  use BlogWeb, :verified_routes

  import Plug.Conn

  alias Blog.Accounts
  alias Blog.Accounts.User

  @max_age_seconds 30 * 24 * 60 * 60

  @doc "Puts a newly signed-in user into a fresh session."
  @spec sign_in(Plug.Conn.t(), User.t()) :: Plug.Conn.t()
  def sign_in(conn, %User{} = user) do
    conn
    # A new session id, so a session cookie planted before sign-in can't be
    # reused after it.
    |> configure_session(renew: true)
    |> clear_session()
    |> put_session("user_id", user.id)
    |> put_session("signed_in_at", System.system_time(:second))
    |> put_session("live_socket_id", live_socket_id(user))
  end

  @doc "Ends the session and disconnects the user's open LiveViews."
  @spec sign_out(Plug.Conn.t()) :: Plug.Conn.t()
  def sign_out(conn) do
    if live_socket_id = get_session(conn, "live_socket_id") do
      BlogWeb.Endpoint.broadcast(live_socket_id, "disconnect", %{})
    end

    configure_session(conn, drop: true)
  end

  defp live_socket_id(user), do: "users_sessions:#{user.id}"

  @doc "Plug: assigns `:current_user`, or `nil` when nobody is signed in."
  def fetch_current_user(conn, _opts) do
    assign(conn, :current_user, user_from_session(get_session(conn)))
  end

  @doc """
  LiveView hooks:

    * `:mount_current_user` assigns `:current_user` (possibly `nil`)
    * `:require_admin` also sends anyone but an admin back to the home page
  """
  def on_mount(:mount_current_user, _params, session, socket) do
    {:cont, mount_current_user(socket, session)}
  end

  def on_mount(:require_admin, _params, session, socket) do
    socket = mount_current_user(socket, session)

    case socket.assigns.current_user do
      %User{admin: true} ->
        {:cont, socket}

      _ ->
        {:halt,
         socket
         |> Phoenix.LiveView.put_flash(:error, "that page is for the blog's admins.")
         |> Phoenix.LiveView.redirect(to: ~p"/")}
    end
  end

  defp mount_current_user(socket, session) do
    socket
    |> Phoenix.Component.assign_new(:current_user, fn -> user_from_session(session) end)
    |> Phoenix.Component.assign(:current_path, "/")
    # Kept current so the header's signin/ link returns to this page.
    |> Phoenix.LiveView.attach_hook(:current_path, :handle_params, fn _params, uri, socket ->
      {:cont, Phoenix.Component.assign(socket, :current_path, URI.parse(uri).path)}
    end)
  end

  defp user_from_session(%{"user_id" => id, "signed_in_at" => at}) when is_integer(at) do
    if System.system_time(:second) - at < @max_age_seconds, do: Accounts.get_user(id)
  end

  defp user_from_session(_session), do: nil

  @doc "Whether `user` may see drafts and use the editor."
  @spec admin?(User.t() | nil) :: boolean()
  def admin?(%User{admin: true}), do: true
  def admin?(_user), do: false

  @doc """
  A path that is safe to send a reader back to after sign-in: a local path,
  never another site (`//evil.example`) or a full URL.
  """
  @spec safe_return_to(term()) :: String.t()
  def safe_return_to("/" <> rest = path) do
    if String.starts_with?(rest, ["/", "\\"]), do: "/", else: path
  end

  def safe_return_to(_other), do: "/"
end
