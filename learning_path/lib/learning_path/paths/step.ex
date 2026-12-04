defmodule LearningPath.Paths.Step do
  @moduledoc "One step of a learning path: raise one skill to its target level."
  use Ecto.Schema
  import Ecto.Changeset

  alias LearningPath.Paths.Checkpoint
  alias LearningPath.Profiles.Profile
  alias LearningPath.Skills.Skill

  @type t :: %__MODULE__{}

  schema "learning_steps" do
    field :position, :integer
    field :status, Ecto.Enum, values: [:todo, :done], default: :todo
    field :from_level, :integer
    field :target_level, :integer
    field :completed_at, :utc_datetime

    embeds_many :checkpoints, Checkpoint, on_replace: :delete

    belongs_to :profile, Profile
    belongs_to :skill, Skill

    timestamps(type: :utc_datetime)
  end

  def create_changeset(step, attrs) do
    step
    |> cast(attrs, [:skill_id, :position, :from_level, :target_level])
    |> put_embed(:checkpoints, Map.get(attrs, :checkpoints, []))
    |> validate_required([:skill_id, :position, :from_level, :target_level])
    |> unique_constraint([:profile_id, :skill_id])
  end

  @doc "Flips one checkpoint and derives the step status from the checklist."
  def toggle_checkpoint_changeset(%__MODULE__{} = step, index) do
    checkpoints =
      List.update_at(step.checkpoints, index, fn checkpoint ->
        %{checkpoint | done: not checkpoint.done}
      end)

    complete? = checkpoints != [] and Enum.all?(checkpoints, & &1.done)

    step
    |> change()
    |> put_embed(:checkpoints, checkpoints)
    |> put_status(complete?)
  end

  def complete_changeset(%__MODULE__{} = step) do
    step
    |> change()
    |> put_embed(:checkpoints, Enum.map(step.checkpoints, &%{&1 | done: true}))
    |> put_status(true)
  end

  defp put_status(changeset, true) do
    case changeset.data.status do
      :done -> changeset
      :todo -> change(changeset, status: :done, completed_at: DateTime.utc_now(:second))
    end
  end

  defp put_status(changeset, false), do: change(changeset, status: :todo, completed_at: nil)

  def done?(%__MODULE__{status: status}), do: status == :done

  def progress(%__MODULE__{checkpoints: checkpoints}) do
    {Enum.count(checkpoints, & &1.done), length(checkpoints)}
  end
end
