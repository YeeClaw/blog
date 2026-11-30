defmodule Blog.AnalyticsTest do
  use ExUnit.Case, async: false

  import BlogWeb.AnalyticsHelpers
  import ExUnit.CaptureLog

  alias Blog.Analytics

  @view %{
    url: "https://blog.test/posts/x?utm_source=feed",
    referrer: "https://news.example/",
    user_agent: "Mozilla/5.0 (X11; Linux x86_64; rv:128.0) Gecko/20100101 Firefox/128.0",
    ip: "203.0.113.9"
  }

  describe "bot?/1" do
    test "flags crawlers, previewers, tools and missing agents" do
      for ua <- [
            nil,
            "",
            "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)",
            "Slackbot-LinkExpanding 1.0 (+https://api.slack.com/robots)",
            "facebookexternalhit/1.1",
            "curl/8.5.0",
            "python-requests/2.32",
            "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 HeadlessChrome/131.0"
          ] do
        assert Analytics.bot?(ua), "expected a bot: #{inspect(ua)}"
      end
    end

    test "lets browsers through" do
      for ua <- [
            @view.user_agent,
            "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Mobile/15E148 Safari/604.1",
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 Edg/131.0.0.0"
          ] do
        refute Analytics.bot?(ua), "expected a browser: #{ua}"
      end
    end
  end

  test "sends nothing when not configured" do
    assert Analytics.track_pageview(@view) == :skipped
  end

  describe "when configured" do
    setup :enable_analytics

    test "sends the reader's agent and IP with the page view" do
      assert Analytics.track_pageview(@view) == :ok

      assert_receive {:plausible, headers, body}
      assert headers["user-agent"] == @view.user_agent
      assert headers["x-forwarded-for"] == "203.0.113.9"

      assert body == %{
               "name" => "pageview",
               "domain" => "blog.test",
               "url" => @view.url,
               "referrer" => "https://news.example/"
             }
    end

    test "leaves out a missing referrer" do
      Analytics.track_pageview(%{@view | referrer: nil})
      assert_receive {:plausible, _headers, body}
      refute Map.has_key?(body, "referrer")
    end

    test "skips bots" do
      assert Analytics.track_pageview(%{@view | user_agent: "Googlebot/2.1"}) == :skipped
      refute_receive {:plausible, _, _}, 100
    end

    test "logs, rather than crashing, when Plausible fails" do
      Req.Test.stub(Blog.Analytics, fn conn -> Plug.Conn.send_resp(conn, 500, "oops") end)

      log =
        capture_log(fn ->
          assert Analytics.track_pageview(@view) == :ok
          wait_for_tasks()
        end)

      assert log =~ "Plausible refused a page view with status 500"
    end
  end

  # Waits for every task under Blog.TaskSupervisor to finish.
  defp wait_for_tasks do
    for pid <- Task.Supervisor.children(Blog.TaskSupervisor) do
      ref = Process.monitor(pid)
      receive do: ({:DOWN, ^ref, :process, ^pid, _} -> :ok)
    end
  end
end
