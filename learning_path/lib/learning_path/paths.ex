defmodule LearningPath.Paths do
  @moduledoc """
  Learning paths: the ordered steps that close a profile's gap, progress
  through them, and how the path adapts when the goal or the profile changes.
  """
  import Ecto.Query

  alias LearningPath.Goals
  alias LearningPath.Paths.{Checkpoint, Event, Planner, Step}
  alias LearningPath.Profiles
  alias LearningPath.Profiles.Profile
  alias LearningPath.Repo
  alias LearningPath.Skills
  alias LearningPath.Skills.Graph

  @type changes :: %{
          added: [String.t()],
          removed: [String.t()],
          satisfied: [String.t()],
          kept_done: non_neg_integer()
        }

  def list_steps(%Profile{id: profile_id}) do
    Repo.all(
      from s in Step,
        where: s.profile_id == ^profile_id,
        order_by: [asc: s.position, asc: s.id],
        preload: :skill
    )
  end

  def get_step!(%Profile{id: profile_id}, id),
    do: Step |> Repo.get_by!(id: id, profile_id: profile_id) |> Repo.preload(:skill)

  def list_events(%Profile{id: profile_id}, limit \\ 15) do
    Repo.all(
      from e in Event,
        where: e.profile_id == ^profile_id,
        order_by: [desc: e.inserted_at, desc: e.id],
        limit: ^limit
    )
  end

  @doc "The step to work on now: the first one not done yet."
  @spec next_step([Step.t()]) :: Step.t() | nil
  def next_step(steps), do: Enum.find(steps, &(not Step.done?(&1)))

  @spec progress([Step.t()]) :: %{
          done: non_neg_integer(),
          total: non_neg_integer(),
          percent: 0..100
        }
  def progress(steps) do
    done = Enum.count(steps, &Step.done?/1)
    total = length(steps)
    %{done: done, total: total, percent: if(total == 0, do: 0, else: div(done * 100, total))}
  end

  @doc """
  Brings the path in line with the current gap analysis.

    * Completed steps are never touched.
    * Steps still in the gap keep their order, including any reorder the user agreed to.
    * New gaps become new steps, placed after their prerequisites.
    * Steps the profile now covers are marked done; steps the goal no longer needs are removed.

  Returns what changed, and records it as a path event when anything did.
  """
  @spec sync(Profile.t()) :: {:ok, changes()}
  def sync(%Profile{} = profile) do
    graph = Skills.graph()
    %{missing: missing, covered: covered} = Goals.gap(profile)
    steps = list_steps(profile)

    Repo.transaction(fn ->
      missing_by_id = Map.new(missing, &{&1.skill.id, &1})
      covered_ids = MapSet.new(covered, & &1.skill.id)

      {done, todo} = Enum.split_with(steps, &Step.done?/1)
      {kept, stale} = Enum.split_with(todo, &Map.has_key?(missing_by_id, &1.skill_id))
      {satisfied, removed} = Enum.split_with(stale, &MapSet.member?(covered_ids, &1.skill_id))

      Enum.each(satisfied, &(&1 |> Step.complete_changeset() |> Repo.update!()))
      Enum.each(removed, &Repo.delete!/1)
      Enum.each(kept, &update_target!(&1, missing_by_id[&1.skill_id]))

      known_ids = MapSet.new(steps, & &1.skill_id)
      added = Enum.reject(missing, &MapSet.member?(known_ids, &1.skill.id))

      Enum.each(added, fn item ->
        %Step{profile_id: profile.id}
        |> Step.create_changeset(%{
          skill_id: item.skill.id,
          position: 0,
          from_level: item.current_level,
          target_level: item.target_level,
          checkpoints: Checkpoint.build(item.skill.name, item.current_level, item.target_level)
        })
        |> Repo.insert!()
      end)

      kept_ids = Enum.map(kept, & &1.skill_id)
      todo_ids = Planner.order(kept_ids ++ Enum.map(added, & &1.skill.id), graph, kept_ids)
      done_ids = Enum.map(done ++ satisfied, & &1.skill_id)
      write_positions!(profile, done_ids ++ todo_ids)

      changes = %{
        added: Enum.map(added, & &1.skill.name),
        removed: Enum.map(removed, & &1.skill.name),
        satisfied: Enum.map(satisfied, & &1.skill.name),
        kept_done: length(done)
      }

      record_sync_event!(profile, steps, changes)
      changes
    end)
  end

  defp update_target!(%Step{target_level: level} = step, %{target_level: level}), do: step

  defp update_target!(step, item),
    do: step |> Ecto.Changeset.change(target_level: item.target_level) |> Repo.update!()

  defp record_sync_event!(_profile, _steps, %{added: [], removed: [], satisfied: []}), do: :ok

  defp record_sync_event!(profile, [], %{added: added}),
    do: record!(profile, :planned, "Planned #{length(added)} steps for the goal.")

  defp record_sync_event!(profile, _steps, changes),
    do: record!(profile, :replanned, describe_changes(changes))

  @doc "A one-paragraph explanation of what a sync did to the path."
  @spec describe_changes(changes()) :: String.t() | nil
  def describe_changes(%{added: [], removed: [], satisfied: []}), do: nil

  def describe_changes(changes) do
    [
      changes.added != [] && "Added #{Enum.join(changes.added, ", ")}.",
      changes.removed != [] && "Removed #{Enum.join(changes.removed, ", ")}, no longer needed.",
      changes.satisfied != [] &&
        "Marked #{Enum.join(changes.satisfied, ", ")} as done, your profile already covers it.",
      changes.kept_done > 0 && "Your #{changes.kept_done} completed steps are kept."
    ]
    |> Enum.filter(&is_binary/1)
    |> Enum.join(" ")
  end

  @doc """
  Ticks or unticks a checkpoint. Ticking the last one completes the step and
  raises the skill in the profile to the step's target level. Unticking a
  completed step reopens it and puts the skill level back.
  """
  @spec toggle_checkpoint(Profile.t(), Step.t(), non_neg_integer()) ::
          {:ok, Step.t(), :completed | :reopened | :progress}
  def toggle_checkpoint(%Profile{} = profile, %Step{} = step, index) do
    step |> Step.toggle_checkpoint_changeset(index) |> save_transition(profile, step)
  end

  @doc "Marks a whole step done at once, for when the user already knows the material."
  def complete_step(%Profile{} = profile, %Step{} = step) do
    step |> Step.complete_changeset() |> save_transition(profile, step)
  end

  defp save_transition(changeset, profile, before) do
    {:ok, {step, transition}} =
      Repo.transaction(fn ->
        step = Repo.update!(changeset)

        transition =
          case {before.status, step.status} do
            {:todo, :done} ->
              {:ok, _} = Profiles.raise_skill_level(profile, step.skill_id, step.target_level)
              record!(profile, :completed, "Completed #{before.skill.name}.")
              :completed

            {:done, :todo} ->
              :ok = Profiles.set_skill_level(profile, step.skill_id, step.from_level)
              record!(profile, :reopened, "Reopened #{before.skill.name}.")
              :reopened

            _ ->
              :progress
          end

        {%{step | skill: before.skill}, transition}
      end)

    {:ok, step, transition}
  end

  @doc """
  Puts the unfinished steps in the given order. The order has to name exactly
  the unfinished steps and respect the skill graph.
  """
  @spec reorder(Profile.t(), [integer()], String.t()) ::
          {:ok, [Step.t()]} | {:error, :stale_order} | {:error, {:violations, list()}}
  def reorder(%Profile{} = profile, todo_skill_ids, summary) do
    steps = list_steps(profile)
    {done, todo} = Enum.split_with(steps, &Step.done?/1)
    graph = Skills.graph()

    cond do
      Enum.sort(todo_skill_ids) != Enum.sort(Enum.map(todo, & &1.skill_id)) ->
        {:error, :stale_order}

      (violations = Planner.violations(todo_skill_ids, graph)) != [] ->
        {:error, {:violations, violations}}

      true ->
        Repo.transaction(fn ->
          write_positions!(profile, Enum.map(done, & &1.skill_id) ++ todo_skill_ids)
          record!(profile, :reordered, summary)
        end)

        {:ok, list_steps(profile)}
    end
  end

  @doc "The hard ordering rules for the unfinished steps, as `{skill, prerequisite}` name pairs."
  @spec prerequisite_pairs([Step.t()], Graph.t()) :: [{String.t(), String.t()}]
  def prerequisite_pairs(steps, graph) do
    todo_ids = for step <- steps, not Step.done?(step), into: MapSet.new(), do: step.skill_id

    for id <- todo_ids,
        ancestor_id <- Graph.ancestors(graph, id),
        MapSet.member?(todo_ids, ancestor_id),
        do: {Graph.name(graph, id), Graph.name(graph, ancestor_id)}
  end

  defp write_positions!(%Profile{id: profile_id}, skill_ids) do
    skill_ids
    |> Enum.with_index()
    |> Enum.each(fn {skill_id, position} ->
      from(s in Step, where: s.profile_id == ^profile_id and s.skill_id == ^skill_id)
      |> Repo.update_all(set: [position: position])
    end)
  end

  defp record!(%Profile{id: profile_id}, kind, summary) do
    Repo.insert!(%Event{profile_id: profile_id, kind: kind, summary: summary})
  end
end
