defmodule BlogWeb.ClientIPTest do
  # Changes application env, so not async.
  use ExUnit.Case, async: false

  alias BlogWeb.ClientIP

  defp socket(peer, x_headers) do
    %Phoenix.LiveView.Socket{
      private: %{connect_info: %{peer_data: %{address: peer}, x_headers: x_headers}}
    }
  end

  setup do
    on_exit(fn -> Application.delete_env(:blog, :client_ip_header) end)
  end

  test "uses the connection's address by default" do
    assert ClientIP.from_socket(socket({203, 0, 113, 7}, [])) == "203.0.113.7"
  end

  test "ignores forwarded headers unless one is configured" do
    socket = socket({10, 0, 0, 1}, [{"x-forwarded-for", "198.51.100.1"}])
    assert ClientIP.from_socket(socket) == "10.0.0.1"
  end

  test "uses the last address in the configured header" do
    Application.put_env(:blog, :client_ip_header, "x-forwarded-for")
    headers = [{"x-forwarded-for", "6.6.6.6, 198.51.100.1"}]

    assert ClientIP.from_socket(socket({10, 0, 0, 1}, headers)) == "198.51.100.1"
  end

  test "falls back to the connection when the header is missing" do
    Application.put_env(:blog, :client_ip_header, "x-forwarded-for")
    assert ClientIP.from_socket(socket({10, 0, 0, 1}, [])) == "10.0.0.1"
  end

  test "formats IPv6 addresses" do
    assert ClientIP.from_socket(socket({0, 0, 0, 0, 0, 0, 0, 1}, [])) == "::1"
  end
end
