defmodule LearningPath.Profiles.Profile do
  @moduledoc """
  A developer: who they are, what they already know, and the goal they are
  working towards. A goal is one of:

    * `:role` – a curated role such as "Backend Node.js developer" (`goal_role`)
    * `:stack` – a single skill to pick up, plus everything it builds on (`goal_skill_id`)
    * `:project` – a free-text description; skills are detected from it (`goal_description`)
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias LearningPath.Goals.Roles
  alias LearningPath.Profiles.ProfileSkill
  alias LearningPath.Skills.Skill

  @type t :: %__MODULE__{}

  @goal_kinds [:role, :stack, :project]

  schema "profiles" do
    field :name, :string
    field :years_experience, :integer, default: 0
    field :goal_kind, Ecto.Enum, values: @goal_kinds
    field :goal_role, :string
    field :goal_description, :string

    belongs_to :goal_skill, Skill
    has_many :skills, ProfileSkill

    timestamps(type: :utc_datetime)
  end

  def goal_kinds, do: @goal_kinds

  def changeset(profile, attrs) do
    profile
    |> cast(attrs, [:name, :years_experience])
    |> update_change(:name, &String.trim/1)
    |> validate_required([:name, :years_experience])
    |> validate_length(:name, max: 80)
    |> validate_number(:years_experience, greater_than_or_equal_to: 0, less_than: 60)
  end

  def goal_changeset(profile, attrs) do
    profile
    |> cast(attrs, [:goal_kind, :goal_role, :goal_skill_id, :goal_description])
    |> validate_required([:goal_kind])
    |> validate_goal_target()
    |> foreign_key_constraint(:goal_skill_id)
  end

  defp validate_goal_target(changeset) do
    case get_field(changeset, :goal_kind) do
      :role ->
        changeset
        |> validate_required(:goal_role, message: "pick a role")
        |> validate_inclusion(:goal_role, Roles.keys())

      :stack ->
        validate_required(changeset, :goal_skill_id, message: "pick the stack to learn")

      :project ->
        changeset
        |> validate_required(:goal_description, message: "describe the project")
        |> validate_length(:goal_description, max: 2_000)

      nil ->
        changeset
    end
  end
end
