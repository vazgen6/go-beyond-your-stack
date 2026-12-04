defmodule LearningPath.Repo.Migrations.CreateGoalRequirements do
  use Ecto.Migration

  def change do
    create table(:goal_requirements) do
      add :profile_id, references(:profiles, on_delete: :delete_all), null: false
      add :skill_id, references(:skills, on_delete: :delete_all), null: false
      add :target_level, :integer, null: false
      add :origin, :string, null: false
      add :excluded, :boolean, null: false, default: false
      add :reason, :string

      timestamps(type: :utc_datetime)
    end

    create unique_index(:goal_requirements, [:profile_id, :skill_id])
  end
end
