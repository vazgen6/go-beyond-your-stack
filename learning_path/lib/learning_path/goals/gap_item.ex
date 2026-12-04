defmodule LearningPath.Goals.GapItem do
  @moduledoc "One row of the gap analysis: a required skill and where the profile stands on it."
  @enforce_keys [:requirement, :skill, :current_level, :target_level]
  defstruct [:requirement, :skill, :current_level, :target_level]

  @type t :: %__MODULE__{}
end
