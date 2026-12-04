defmodule LearningPath.Paths.Event do
  @moduledoc """
  A change to a learning path, kept so the user can see what happened to it:
  steps added or removed after a goal change, a reorder agreed with the coach,
  a step completed.
  """
  use Ecto.Schema

  @type t :: %__MODULE__{}

  schema "path_events" do
    field :kind, Ecto.Enum, values: [:planned, :replanned, :reordered, :completed, :reopened]
    field :summary, :string

    belongs_to :profile, LearningPath.Profiles.Profile

    timestamps(type: :utc_datetime, updated_at: false)
  end
end
