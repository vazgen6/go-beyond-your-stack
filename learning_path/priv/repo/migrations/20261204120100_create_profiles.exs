defmodule LearningPath.Repo.Migrations.CreateProfiles do
  use Ecto.Migration

  def change do
    create table(:profiles) do
      add :name, :string, null: false
      add :years_experience, :integer, null: false, default: 0
      add :goal_kind, :string
      add :goal_role, :string
      add :goal_description, :text
      add :goal_skill_id, references(:skills, on_delete: :nilify_all)

      timestamps(type: :utc_datetime)
    end

    create table(:profile_skills) do
      add :profile_id, references(:profiles, on_delete: :delete_all), null: false
      add :skill_id, references(:skills, on_delete: :delete_all), null: false
      add :level, :integer, null: false
      add :years, :integer, null: false, default: 0

      timestamps(type: :utc_datetime)
    end

    create unique_index(:profile_skills, [:profile_id, :skill_id])
  end
end
