defmodule LearningPath.Repo do
  use Ecto.Repo,
    otp_app: :learning_path,
    adapter: Ecto.Adapters.SQLite3
end
