defmodule LearningPath.Paths.Checkpoint do
  @moduledoc """
  One concrete thing to do inside a step. A step is done when every
  checkpoint is done.
  """
  use Ecto.Schema
  import Ecto.Changeset

  @type t :: %__MODULE__{}

  @primary_key false
  embedded_schema do
    field :title, :string
    field :done, :boolean, default: false
  end

  def changeset(checkpoint, attrs) do
    checkpoint
    |> cast(attrs, [:title, :done])
    |> validate_required([:title])
  end

  @doc """
  The default checkpoints for raising `skill_name` from `from_level` to
  `target_level`. Starting from zero adds an orientation task; higher targets
  add deeper practice.
  """
  @spec build(String.t(), 0..5, 1..5) :: [t()]
  def build(skill_name, from_level, target_level) do
    [
      from_level == 0 &&
        "Do the official getting-started guide for #{skill_name}",
      from_level > 0 &&
        "List what you already know about #{skill_name} and the gaps to close",
      "Build a small exercise that uses #{skill_name}",
      target_level >= 3 &&
        "Use #{skill_name} in a real project feature and explain the trade-offs",
      target_level >= 4 &&
        "Study advanced #{skill_name} topics: performance, internals, edge cases"
    ]
    |> Enum.filter(&is_binary/1)
    |> Enum.map(&%__MODULE__{title: &1})
  end
end
