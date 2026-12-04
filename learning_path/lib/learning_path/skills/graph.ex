defmodule LearningPath.Skills.Graph do
  @moduledoc """
  An in-memory view of the skill graph for traversal.

  Built once per request from the `skills` table, so the planning code can stay
  pure and be tested without the database.
  """
  alias LearningPath.Skills.Skill

  defstruct by_id: %{}, by_name: %{}

  @type t :: %__MODULE__{by_id: %{integer() => Skill.t()}, by_name: %{String.t() => Skill.t()}}

  @spec new([Skill.t()]) :: t()
  def new(skills) do
    %__MODULE__{
      by_id: Map.new(skills, &{&1.id, &1}),
      by_name: Map.new(skills, &{String.downcase(&1.name), &1})
    }
  end

  @spec fetch!(t(), integer()) :: Skill.t()
  def fetch!(%__MODULE__{by_id: by_id}, id), do: Map.fetch!(by_id, id)

  @spec find_by_name(t(), String.t()) :: Skill.t() | nil
  def find_by_name(%__MODULE__{by_name: by_name}, name),
    do: Map.get(by_name, name |> String.trim() |> String.downcase())

  @spec skills(t()) :: [Skill.t()]
  def skills(%__MODULE__{by_id: by_id}), do: by_id |> Map.values() |> Enum.sort_by(& &1.name)

  @doc """
  Returns the ids of every ancestor of `id`, root first.
  Stops on a cycle instead of looping, since custom skills can be re-parented.
  """
  @spec ancestors(t(), integer()) :: [integer()]
  def ancestors(graph, id), do: walk_up(graph, id, [], MapSet.new([id]))

  defp walk_up(graph, id, acc, seen) do
    case Map.get(graph.by_id, id) do
      %Skill{parent_id: nil} ->
        acc

      %Skill{parent_id: parent_id} ->
        if MapSet.member?(seen, parent_id) or not Map.has_key?(graph.by_id, parent_id) do
          acc
        else
          walk_up(graph, parent_id, [parent_id | acc], MapSet.put(seen, parent_id))
        end

      nil ->
        acc
    end
  end

  @doc "True when `ancestor_id` must be learned before `id`."
  @spec ancestor?(t(), integer(), integer()) :: boolean()
  def ancestor?(graph, ancestor_id, id), do: ancestor_id in ancestors(graph, id)

  @spec name(t(), integer()) :: String.t()
  def name(graph, id), do: fetch!(graph, id).name
end
