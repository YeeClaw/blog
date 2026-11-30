defmodule BlogWeb.AuthControllerTest do
  use BlogWeb.ConnCase, async: false

  alias BlogWeb.UserAuth

  # The Authentik round trip itself (Oidcc.Plug.Authorize and
  # AuthorizationCallback) needs a live provider and isn't exercised here;
  # what happens with its claims is covered by Blog.AccountsTest.

  test "sign-in explains itself when it isn't configured", %{conn: conn} do
    conn = get(conn, ~p"/auth/sign-in")

    assert redirected_to(conn) == "/"
    assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "isn't set up"
  end

  test "signing out ends the session", %{conn: conn} do
    conn = conn |> sign_in(user_fixture()) |> delete(~p"/auth/sign-out")

    assert redirected_to(conn) == "/"
    conn = get(recycle(conn), ~p"/")
    assert conn.assigns.current_user == nil
  end

  test "a sign-in expires after 30 days", %{conn: conn} do
    user = user_fixture()
    long_ago = System.system_time(:second) - 31 * 24 * 60 * 60

    conn =
      conn
      |> init_test_session(%{"user_id" => user.id, "signed_in_at" => long_ago})
      |> get(~p"/")

    assert conn.assigns.current_user == nil
  end

  describe "safe_return_to/1" do
    test "keeps local paths" do
      assert UserAuth.safe_return_to("/posts/x/discuss") == "/posts/x/discuss"
    end

    test "refuses other sites and anything else" do
      for bad <- ["//evil.example", "/\\\\evil.example", "https://evil.example", nil, 42] do
        assert UserAuth.safe_return_to(bad) == "/"
      end
    end
  end
end
