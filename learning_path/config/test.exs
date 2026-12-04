import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :learning_path, LearningPath.Repo,
  database: Path.expand("../learning_path_test.db", __DIR__),
  pool_size: 5,
  pool: Ecto.Adapters.SQL.Sandbox

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :learning_path, LearningPathWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "vGjOcIvTXGIEWfUZG7Jt9jCSEtjdGsJyzq+tgX4Fttn6Vnm1QrTmbjmahXZoydPO",
  server: false

# Never call the real API in tests: requests go to Req.Test stubs, and there is
# no key unless a test passes one.
config :learning_path, LearningPath.LLM.Anthropic,
  api_key: nil,
  max_retries: 0,
  req_options: [plug: {Req.Test, LearningPath.LLM.Anthropic}]

# Print only errors during test; the coach logs a warning on every fallback
config :logger, level: :error

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
