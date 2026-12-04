defmodule LearningPath.Coach.Referee do
  @moduledoc """
  The rule-based side of the coach. Pure functions over the skill graph.

    * `settle/3` checks any proposed order, from the user or the LLM, and turns
      it into the closest order the graph allows.
    * `respond/3` is the offline coach: it reads simple requests such as
      "Docker before TypeScript" or "Kubernetes first" and argues from the graph
      when the LLM cannot be reached.
  """
  alias LearningPath.Goals.SkillDetector
  alias LearningPath.Paths.Planner
  alias LearningPath.Skills.Graph

  @type reply :: %{
          verdict: :agree | :disagree | :compromise | :explain,
          content: String.t(),
          proposal: [integer()] | nil
        }

  @doc """
  Settles a requested order of unfinished steps against the graph.

  Returns `{:unchanged, current}` when nothing would move, `{:as_requested, order}`
  when the request is valid, or `{:adjusted, order}` when prerequisites had to
  move up with the requested skills.
  """
  @spec settle([integer()], [integer()], Graph.t()) ::
          {:unchanged | :as_requested | :adjusted, [integer()]}
  def settle(requested, current, graph) do
    requested = Enum.filter(requested, &(&1 in current))
    order = Planner.order(current, graph, requested)

    cond do
      order == current -> {:unchanged, current}
      order == Enum.uniq(requested ++ current) -> {:as_requested, order}
      true -> {:adjusted, order}
    end
  end

  @doc """
  Answers a chat message without an LLM. `todo` is the list of unfinished
  skills, in path order.
  """
  @spec respond(String.t(), [LearningPath.Skills.Skill.t()], Graph.t()) :: reply()
  def respond(text, todo, graph) do
    current = Enum.map(todo, & &1.id)

    case intent(text, todo) do
      {:move, skill, request} ->
        judge(skill, request, current, graph)

      {:explain, skill} ->
        explain(skill, current, graph)

      :unknown ->
        %{
          verdict: :explain,
          proposal: nil,
          content:
            "I can only check concrete moves right now. Try \"Docker before TypeScript\", " <>
              "\"Kubernetes first\" or \"Jest later\", or ask \"why Redis?\"."
        }
    end
  end

  defp intent(text, todo) do
    mentioned = SkillDetector.detect(text, todo)
    lower = String.downcase(text)

    cond do
      match?([_, _ | _], mentioned) and lower =~ ~r/\b(before|ahead of|prior to)\b/ ->
        [a, b | _] = mentioned
        {:move, a, {:before, b}}

      match?([_, _ | _], mentioned) and lower =~ ~r/\bafter\b/ ->
        [a, b | _] = mentioned
        {:move, a, {:after, b}}

      mentioned != [] and lower =~ ~r/\b(first|start with|begin with|earlier|sooner|asap|priorit)/ ->
        {:move, hd(mentioned), :first}

      mentioned != [] and lower =~ ~r/\b(last|later|postpone|defer|at the end)\b/ ->
        {:move, hd(mentioned), :last}

      mentioned != [] ->
        {:explain, hd(mentioned)}

      true ->
        :unknown
    end
  end

  defp judge(skill, request, current, graph) do
    requested = move(current, skill.id, request)

    case settle(requested, current, graph) do
      {:unchanged, _} ->
        %{
          verdict: :disagree,
          proposal: nil,
          content: unchanged_reason(skill, request, current, graph)
        }

      {:as_requested, order} ->
        %{
          verdict: :agree,
          proposal: order,
          content:
            "Fair enough. Nothing in the skill graph forces the current order, so " <>
              "#{describe(skill, request)} works. Apply it if you're sure."
        }

      {:adjusted, order} ->
        %{
          verdict: :compromise,
          proposal: order,
          content: compromise_reason(skill, current, graph)
        }
    end
  end

  defp compromise_reason(skill, current, graph) do
    case blockers(skill.id, current, graph) do
      [] ->
        dependents = dependents(skill.id, current, graph)

        "#{names(dependents, graph)} #{verb(dependents)} on #{skill.name}, so it can only " <>
          "move back as far as just before #{pronoun(dependents)}. That's my compromise."

      blockers ->
        "#{skill.name} builds on #{names(blockers, graph)}, so I can't put it ahead of " <>
          "#{pronoun(blockers)}. Compromise: #{names(blockers, graph)} moves up with it."
    end
  end

  defp unchanged_reason(skill, {:before, other}, current, graph) do
    verdict =
      if index(current, skill.id) < index(current, other.id) do
        "#{skill.name} already comes before #{other.name}."
      else
        "#{skill.name} can't go before #{other.name}: it builds on #{other.name}."
      end

    verdict <> " " <> position_sentence(skill, current, graph)
  end

  defp unchanged_reason(skill, :first, current, graph) do
    case blockers(skill.id, current, graph) do
      [] ->
        "#{skill.name} is already first."

      blockers ->
        "#{skill.name} can't go any earlier: it builds on #{names(blockers, graph)}, " <>
          "which you haven't finished yet. Do #{pronoun(blockers)} first and " <>
          "#{skill.name} comes right after."
    end
  end

  defp unchanged_reason(skill, _request, current, graph),
    do:
      "That order is already as close as the graph allows. " <>
        position_sentence(skill, current, graph)

  defp explain(skill, current, graph) do
    %{verdict: :explain, proposal: nil, content: position_sentence(skill, current, graph)}
  end

  defp position_sentence(skill, current, graph) do
    blockers = blockers(skill.id, current, graph)
    dependents = dependents(skill.id, current, graph)

    [
      "#{skill.name} is step #{index(current, skill.id) + 1} of #{length(current)}.",
      blockers != [] && "It builds on #{names(blockers, graph)}.",
      dependents != [] && "#{names(dependents, graph)} #{verb(dependents)} on it.",
      (blockers == [] and dependents == []) &&
        "Nothing else on your path depends on it, so you can move it freely."
    ]
    |> Enum.filter(&is_binary/1)
    |> Enum.join(" ")
  end

  defp blockers(skill_id, current, graph),
    do: graph |> Graph.ancestors(skill_id) |> Enum.filter(&(&1 in current))

  defp dependents(skill_id, current, graph),
    do: Enum.filter(current, &Graph.ancestor?(graph, skill_id, &1))

  defp move(current, id, request) do
    rest = List.delete(current, id)

    case request do
      :first -> [id | rest]
      :last -> rest ++ [id]
      {:before, other} -> List.insert_at(rest, index(rest, other.id), id)
      {:after, other} -> List.insert_at(rest, index(rest, other.id) + 1, id)
    end
  end

  defp describe(skill, :first), do: "starting with #{skill.name}"
  defp describe(skill, :last), do: "leaving #{skill.name} for last"
  defp describe(skill, {:before, other}), do: "#{skill.name} before #{other.name}"
  defp describe(skill, {:after, other}), do: "#{skill.name} after #{other.name}"

  defp index(list, id), do: Enum.find_index(list, &(&1 == id))
  defp names(ids, graph), do: ids |> Enum.map(&Graph.name(graph, &1)) |> Enum.join(" and ")
  defp pronoun([_]), do: "it"
  defp pronoun(_), do: "them"
  defp verb([_]), do: "builds"
  defp verb(_), do: "build"
end
