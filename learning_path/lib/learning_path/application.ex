defmodule LearningPath.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      LearningPathWeb.Telemetry,
      LearningPath.Repo,
      {Ecto.Migrator,
       repos: Application.fetch_env!(:learning_path, :ecto_repos), skip: skip_migrations?()},
      {DNSCluster, query: Application.get_env(:learning_path, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: LearningPath.PubSub},
      # Start a worker by calling: LearningPath.Worker.start_link(arg)
      # {LearningPath.Worker, arg},
      # Start to serve requests, typically the last entry
      LearningPathWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: LearningPath.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    LearningPathWeb.Endpoint.config_change(changed, removed)
    :ok
  end

  defp skip_migrations?() do
    # By default, sqlite migrations are run when using a release
    System.get_env("RELEASE_NAME") == nil
  end
end
