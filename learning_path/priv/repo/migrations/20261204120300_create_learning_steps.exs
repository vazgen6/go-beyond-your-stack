defmodule LearningPath.Repo.Migrations.CreateLearningSteps do
  use Ecto.Migration

  def change do
    create table(:learning_steps) do
      add :profile_id, references(:profiles, on_delete: :delete_all), null: false
      add :skill_id, references(:skills, on_delete: :delete_all), null: false
      add :position, :integer, null: false
      add :status, :string, null: false, default: "todo"
      add :from_level, :integer, null: false
      add :target_level, :integer, null: false
      add :checkpoints, {:array, :map}, null: false
      add :completed_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create unique_index(:learning_steps, [:profile_id, :skill_id])
    create index(:learning_steps, [:profile_id, :position])

    create table(:path_events) do
      add :profile_id, references(:profiles, on_delete: :delete_all), null: false
      add :kind, :string, null: false
      add :summary, :text, null: false

      timestamps(type: :utc_datetime, updated_at: false)
    end

    create index(:path_events, [:profile_id])
  end
end
