defmodule LearningPath.Profiles.ProfileSkill do
  @moduledoc """
  A skill a developer already has, with a self-assessed level and years of use.

  Levels: 1 beginner, 2 working knowledge, 3 independent, 4 advanced, 5 expert.
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias LearningPath.Profiles.Profile
  alias LearningPath.Skills.Skill

  @type t :: %__MODULE__{}

  @levels 1..5

  schema "profile_skills" do
    field :level, :integer
    field :years, :integer, default: 0

    belongs_to :profile, Profile
    belongs_to :skill, Skill

    timestamps(type: :utc_datetime)
  end

  def levels, do: @levels

  def level_label(0), do: "none"
  def level_label(1), do: "beginner"
  def level_label(2), do: "working knowledge"
  def level_label(3), do: "independent"
  def level_label(4), do: "advanced"
  def level_label(5), do: "expert"

  def changeset(profile_skill, attrs) do
    profile_skill
    |> cast(attrs, [:skill_id, :level, :years])
    |> validate_required([:skill_id, :level, :years])
    |> validate_inclusion(:level, @levels)
    |> validate_number(:years, greater_than_or_equal_to: 0, less_than: 60)
    |> unique_constraint([:profile_id, :skill_id], message: "is already in your profile")
    |> foreign_key_constraint(:skill_id)
  end
end
