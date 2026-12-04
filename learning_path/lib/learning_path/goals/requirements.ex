defmodule LearningPath.Goals.Requirements do
  @moduledoc """
  Turns a goal into the list of skills it requires, starting from the skill
  graph. Pure: takes the graph, returns plain maps.
  """
  alias LearningPath.Goals.{Roles, SkillDetector}
  alias LearningPath.Profiles.Profile
  alias LearningPath.Skills.Graph

  @stack_target 3
  @project_target 3
  @prerequisite_target 2

  @type requirement :: %{
          skill_id: integer(),
          target_level: 1..5,
          origin: :goal | :prerequisite,
          reason: String.t()
        }

  @doc """
  The skills a goal names directly, as `{skill_id, target_level}` pairs.
  Role skills missing from the graph are skipped rather than failing the goal.
  """
  @spec goal_skills(Profile.t(), Graph.t()) :: [{integer(), 1..5}]
  def goal_skills(%Profile{goal_kind: :role, goal_role: key}, graph) do
    case Roles.fetch(key) do
      nil ->
        []

      role ->
        for {name, level} <- role.skills,
            skill = Graph.find_by_name(graph, name),
            do: {skill.id, level}
    end
  end

  def goal_skills(%Profile{goal_kind: :stack, goal_skill_id: skill_id}, _graph)
      when is_integer(skill_id),
      do: [{skill_id, @stack_target}]

  def goal_skills(%Profile{goal_kind: :project, goal_description: description}, graph)
      when is_binary(description) do
    description
    |> SkillDetector.detect(graph)
    |> Enum.map(&{&1.id, @project_target})
  end

  def goal_skills(%Profile{}, _graph), do: []

  @doc """
  Expands goal skills with their ancestors in the graph. Each ancestor comes
  right before the first skill that needs it, so the list is already in a
  sensible learning order.
  """
  @spec build(Profile.t(), Graph.t()) :: [requirement()]
  def build(%Profile{} = profile, %Graph{} = graph) do
    profile
    |> goal_skills(graph)
    |> expand(graph)
  end

  @spec expand([{integer(), 1..5}], Graph.t()) :: [requirement()]
  def expand(goal_skills, graph) do
    goal_ids = MapSet.new(goal_skills, &elem(&1, 0))

    {requirements, _index} =
      Enum.reduce(goal_skills, {[], %{}}, fn {skill_id, level}, acc ->
        prerequisites =
          graph
          |> Graph.ancestors(skill_id)
          |> Enum.reject(&MapSet.member?(goal_ids, &1))
          |> Enum.map(fn ancestor_id ->
            %{
              skill_id: ancestor_id,
              target_level: @prerequisite_target,
              origin: :prerequisite,
              reason: "#{Graph.name(graph, skill_id)} builds on it"
            }
          end)

        goal = %{
          skill_id: skill_id,
          target_level: level,
          origin: :goal,
          reason: "named by the goal"
        }

        Enum.reduce(prerequisites ++ [goal], acc, &merge/2)
      end)

    Enum.reverse(requirements)
  end

  defp merge(%{skill_id: id} = requirement, {list, index}) do
    case index do
      %{^id => _} ->
        {Enum.map(list, &raise_target(&1, requirement)), index}

      _ ->
        {[requirement | list], Map.put(index, id, true)}
    end
  end

  defp raise_target(%{skill_id: id} = existing, %{skill_id: id} = new) do
    %{existing | target_level: max(existing.target_level, new.target_level)}
  end

  defp raise_target(existing, _new), do: existing
end
