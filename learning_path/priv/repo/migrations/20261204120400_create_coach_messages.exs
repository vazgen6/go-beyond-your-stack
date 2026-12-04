defmodule LearningPath.Repo.Migrations.CreateCoachMessages do
  use Ecto.Migration

  def change do
    create table(:coach_messages) do
      add :profile_id, references(:profiles, on_delete: :delete_all), null: false
      add :role, :string, null: false
      add :content, :text, null: false
      add :verdict, :string
      add :source, :string
      add :error, :string
      add :proposal, {:array, :integer}
      add :proposal_status, :string

      timestamps(type: :utc_datetime)
    end

    create index(:coach_messages, [:profile_id])
  end
end
