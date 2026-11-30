defmodule Blog.Analytics do
  @moduledoc """
  Page views for a self-hosted Plausible, sent from the server through its
  Events API rather than by a script in the page, so reader pages stay free
  of JavaScript and inside the 14kb first response.

  Plausible counts unique visitors without cookies, from a hash of the
  User-Agent and IP. This module forwards the reader's own: sending the
  server's IP would make Plausible drop the event as bot traffic, while
  still answering 202.

  Plausible Community Edition filters bots by User-Agent and referrer spam
  only, and every crawler reaches a server-rendered page, so obvious bots
  are dropped here before anything is sent.

  Configured by `PLAUSIBLE_URL` and `PLAUSIBLE_DOMAIN` (config/runtime.exs).
  With either missing, nothing is sent.
  """

  require Logger

  @typedoc "One page view, as the reader's request described it."
  @type pageview :: %{
          required(:url) => String.t(),
          required(:user_agent) => String.t() | nil,
          required(:ip) => String.t() | nil,
          optional(:referrer) => String.t() | nil
        }

  # Crawlers, link previewers, uptime checkers and HTTP libraries. Matched
  # anywhere in the User-Agent, ignoring case.
  @bot ~r/bot|crawl|spider|slurp|scrap|preview|fetch|monitor|uptime|check|lighthouse|headless|phantom|curl|wget|httpie|python|go-http|java\/|okhttp|libwww|axios|node-fetch|ruby|perl|php\/|facebookexternalhit|embedly|whatsapp|feed/i

  @doc "Whether page views are being sent anywhere."
  @spec enabled?() :: boolean()
  def enabled?, do: config(:url) != nil and config(:domain) != nil

  @doc """
  Whether a User-Agent looks like a bot. A missing one counts as a bot:
  every browser sends one.
  """
  @spec bot?(String.t() | nil) :: boolean()
  def bot?(nil), do: true
  def bot?(""), do: true
  def bot?(user_agent), do: Regex.match?(@bot, user_agent)

  @doc """
  Records a page view, unless analytics is off or the reader is a bot.
  Returns at once: the event goes out from a supervised task, so a slow or
  unreachable Plausible never holds up a page.
  """
  @spec track_pageview(pageview()) :: :ok | :skipped
  def track_pageview(%{url: _, user_agent: user_agent} = view) do
    if enabled?() and not bot?(user_agent) do
      {:ok, _pid} = Task.Supervisor.start_child(Blog.TaskSupervisor, fn -> send_event(view) end)
      :ok
    else
      :skipped
    end
  end

  defp send_event(view) do
    headers =
      [{"user-agent", view.user_agent}, {"content-type", "application/json"}] ++
        if(view.ip, do: [{"x-forwarded-for", view.ip}], else: [])

    body =
      %{name: "pageview", domain: config(:domain), url: view.url}
      |> then(fn body ->
        if referrer = view[:referrer], do: Map.put(body, :referrer, referrer), else: body
      end)

    request =
      Req.new(
        url: String.trim_trailing(config(:url), "/") <> "/api/event",
        headers: headers,
        json: body,
        receive_timeout: 3_000,
        connect_options: [timeout: 3_000],
        retry: false
      )
      |> Req.merge(config(:req_options) || [])

    case Req.post(request) do
      {:ok, %{status: status}} when status in 200..299 ->
        :ok

      {:ok, %{status: status}} ->
        Logger.warning("Plausible refused a page view with status #{status}")

      {:error, reason} ->
        Logger.warning("Plausible unreachable: #{inspect(reason)}")
    end
  end

  defp config(key), do: Application.get_env(:blog, __MODULE__, [])[key]
end
