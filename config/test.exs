import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :blog, Blog.Repo,
  database: Path.expand("../blog_test.db", __DIR__),
  pool_size: 5,
  pool: Ecto.Adapters.SQL.Sandbox

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :blog, BlogWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "wx7rCtXnzgVJALG/MxYMWSn4mZnpxox1XfoCD1pfBjnWVjFm2jEwNvXN4Hf/LkOl",
  server: false

# In test we don't send emails
config :blog, Blog.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true

# Analytics requests go to a Req.Test stub in tests (see Blog.AnalyticsTest).
config :blog, Blog.Analytics, req_options: [plug: {Req.Test, Blog.Analytics}]

# Editor autosave timers never fire on their own in tests; tests send the
# {:autosave, seq} message themselves (see BlogWeb.PostLive.EditorTest).
config :blog, :autosave_delay_ms, :timer.minutes(10)
