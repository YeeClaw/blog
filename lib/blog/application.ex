defmodule Blog.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      BlogWeb.Telemetry,
      Blog.Repo,
      {Ecto.Migrator,
       repos: Application.fetch_env!(:blog, :ecto_repos), skip: skip_migrations?()},
      {DNSCluster, query: Application.get_env(:blog, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Blog.PubSub},
      # Fire-and-forget work that must never hold up a response, such as
      # sending analytics events.
      {Task.Supervisor, name: Blog.TaskSupervisor},
      {Blog.RateLimiter, clean_period: :timer.minutes(1)},
      # Fetches and refreshes Authentik's OpenID configuration and keys, when
      # sign-in is configured.
      oidc_provider(),
      # Start a worker by calling: Blog.Worker.start_link(arg)
      # {Blog.Worker, arg},
      # Start to serve requests, typically the last entry
      BlogWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Blog.Supervisor]
    Supervisor.start_link(Enum.reject(children, &is_nil/1), opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    BlogWeb.Endpoint.config_change(changed, removed)
    :ok
  end

  defp oidc_provider do
    case Application.get_env(:blog, :oidc, [])[:issuer] do
      nil -> nil
      issuer -> {Oidcc.ProviderConfiguration.Worker, %{issuer: issuer, name: Blog.Authentik}}
    end
  end

  defp skip_migrations?() do
    # By default, sqlite migrations are run when using a release
    System.get_env("RELEASE_NAME") == nil
  end
end
