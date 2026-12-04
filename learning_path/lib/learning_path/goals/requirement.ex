defmodule LearningPath.Goals.Requirement do
  @moduledoc """
  A skill the goal needs, and the level it needs it at.

  `origin` records why it is there:

    * `:goal` – named by the goal itself
    * `:prerequisite` – an ancestor in the skill graph of a goal skill
    * `:manual` – added by the user on the gap page

  Removing a generated requirement sets `excluded` rather than deleting the
  row, so the removal survives when the goal is regenerated.
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias LearningPath.Profiles.Profile
  alias LearningPath.Skills.Skill

  @type t :: %__MODULE__{}

  schema "goal_requirements" do
    field :target_level, :integer
    field :origin, Ecto.Enum, values: [:goal, :prerequisite, :manual]
    field :excluded, :boolean, default: false
    field :reason, :string

    belongs_to :profile, Profile
    belongs_to :skill, Skill

    timestamps(type: :utc_datetime)
  end

  def changeset(requirement, attrs) do
    requirement
    |> cast(attrs, [:skill_id, :target_level, :origin, :excluded, :reason])
    |> validate_required([:skill_id, :target_level, :origin])
    |> validate_inclusion(:target_level, 1..5)
    |> unique_constraint([:profile_id, :skill_id], message: "is already part of the goal")
    |> foreign_key_constraint(:skill_id)
  end
end
