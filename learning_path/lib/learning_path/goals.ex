defmodule LearningPath.Goals do
  @moduledoc """
  Goals, the requirements they produce, and the gap analysis between a
  profile's skills and those requirements.
  """
  import Ecto.Query

  alias Ecto.Multi
  alias LearningPath.Goals.{GapItem, Requirement, Requirements, Roles}
  alias LearningPath.Profiles
  alias LearningPath.Profiles.Profile
  alias LearningPath.Repo
  alias LearningPath.Skills
  alias LearningPath.Skills.Graph

  def change_goal(%Profile{} = profile, attrs \\ %{}), do: Profile.goal_changeset(profile, attrs)

  @doc "Human-readable title of the profile's goal."
  def goal_title(%Profile{goal_kind: nil}), do: nil

  def goal_title(%Profile{goal_kind: :role, goal_role: key}) do
    case Roles.fetch(key) do
      nil -> "Unknown role"
      role -> role.title
    end
  end

  def goal_title(%Profile{goal_kind: :stack, goal_skill: %{name: name}}), do: "Learn #{name}"
  def goal_title(%Profile{goal_kind: :stack}), do: "Learn a new stack"

  def goal_title(%Profile{goal_kind: :project, goal_description: description}),
    do: "Project: " <> String.slice(description || "", 0, 60)

  @doc """
  Saves the goal and regenerates its requirements from the skill graph.

  Manual requirements and exclusions the user made on the gap page are kept
  when they still apply; requirements the new goal no longer needs are dropped.
  """
  def set_goal(%Profile{} = profile, attrs) do
    changeset = Profile.goal_changeset(profile, attrs)

    Multi.new()
    |> Multi.update(:profile, changeset)
    |> Multi.run(:requirements, fn _repo, %{profile: profile} ->
      {:ok, regenerate_requirements(profile, Skills.graph())}
    end)
    |> Repo.transaction()
    |> case do
      {:ok, %{profile: profile}} -> {:ok, Repo.preload(profile, :goal_skill, force: true)}
      {:error, :profile, changeset, _} -> {:error, changeset}
    end
  end

  defp regenerate_requirements(%Profile{id: profile_id} = profile, graph) do
    generated = Requirements.build(profile, graph)
    generated_ids = MapSet.new(generated, & &1.skill_id)

    existing = Repo.all(from r in Requirement, where: r.profile_id == ^profile_id)

    stale_ids =
      for r <- existing,
          r.origin != :manual,
          not MapSet.member?(generated_ids, r.skill_id),
          do: r.id

    Repo.delete_all(from r in Requirement, where: r.id in ^stale_ids)

    excluded = for r <- existing, r.excluded, into: MapSet.new(), do: r.skill_id
    now = DateTime.utc_now(:second)

    rows =
      for requirement <- generated do
        Map.merge(requirement, %{
          profile_id: profile_id,
          excluded: MapSet.member?(excluded, requirement.skill_id),
          inserted_at: now,
          updated_at: now
        })
      end

    Repo.insert_all(Requirement, rows,
      on_conflict: {:replace, [:target_level, :origin, :reason, :updated_at]},
      conflict_target: [:profile_id, :skill_id]
    )
  end

  @doc "All requirements, in the order they were generated, with skills preloaded."
  def list_requirements(%Profile{id: profile_id}) do
    Repo.all(
      from r in Requirement,
        where: r.profile_id == ^profile_id,
        order_by: [asc: r.inserted_at, asc: r.id],
        preload: :skill
    )
  end

  @doc """
  Adds a skill to the goal by hand. Its ancestors in the graph that the goal
  does not cover yet are added as prerequisites, so the path stays learnable.
  """
  def add_requirement(%Profile{id: profile_id}, skill_id, target_level) do
    graph = Skills.graph()
    existing = Map.new(list_requirements(%Profile{id: profile_id}), &{&1.skill_id, &1})

    Repo.transaction(fn ->
      for ancestor_id <- Graph.ancestors(graph, skill_id),
          not Map.has_key?(existing, ancestor_id) do
        insert_requirement!(profile_id, %{
          skill_id: ancestor_id,
          target_level: 2,
          origin: :prerequisite,
          reason: "#{Graph.name(graph, skill_id)} builds on it"
        })
      end

      case existing do
        %{^skill_id => requirement} ->
          requirement
          |> Requirement.changeset(%{excluded: false, target_level: target_level})
          |> Repo.update!()

        _ ->
          insert_requirement!(profile_id, %{
            skill_id: skill_id,
            target_level: target_level,
            origin: :manual,
            reason: "added by you"
          })
      end
    end)
  end

  defp insert_requirement!(profile_id, attrs) do
    %Requirement{profile_id: profile_id}
    |> Requirement.changeset(attrs)
    |> Repo.insert!()
  end

  @doc "Removes a skill from the goal. Generated ones are excluded so they stay removed."
  def remove_requirement(%Requirement{origin: :manual} = requirement),
    do: Repo.delete(requirement)

  def remove_requirement(%Requirement{} = requirement),
    do: requirement |> Ecto.Changeset.change(excluded: true) |> Repo.update()

  def restore_requirement(%Requirement{} = requirement),
    do: requirement |> Ecto.Changeset.change(excluded: false) |> Repo.update()

  def get_requirement!(%Profile{id: profile_id}, id),
    do: Repo.get_by!(Requirement, id: id, profile_id: profile_id)

  @doc """
  Gap analysis: which required skills are missing or below target, which are
  already covered by the profile (and can be skipped), and which the user removed.
  """
  @spec gap(Profile.t()) :: %{
          missing: [GapItem.t()],
          covered: [GapItem.t()],
          excluded: [GapItem.t()]
        }
  def gap(%Profile{} = profile) do
    analyse(list_requirements(profile), Profiles.levels(profile))
  end

  @doc false
  def analyse(requirements, levels) do
    items =
      Enum.map(requirements, fn requirement ->
        %GapItem{
          requirement: requirement,
          skill: requirement.skill,
          current_level: Map.get(levels, requirement.skill_id, 0),
          target_level: requirement.target_level
        }
      end)

    {excluded, included} = Enum.split_with(items, & &1.requirement.excluded)
    {covered, missing} = Enum.split_with(included, &(&1.current_level >= &1.target_level))

    %{missing: missing, covered: covered, excluded: excluded}
  end
end
