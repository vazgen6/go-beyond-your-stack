defmodule LearningPath.Paths.Planner do
  @moduledoc """
  Orders learning steps.

  The only hard rule comes from the skill graph: a skill comes after every
  ancestor that is also on the path (JavaScript before TypeScript before
  Angular). Everything else is a preference, which is what the coach and the
  user argue about.
  """
  alias LearningPath.Skills.Graph

  @doc """
  Returns `skill_ids` in an order that satisfies the graph and stays as close
  as possible to `preferred`.

  This is a topological sort. When a skill is wanted early, its prerequisites
  move up with it instead of the skill sinking to where the prerequisites
  were: each skill ranks as early as the earliest skill that depends on it.
  Skills missing from `preferred` keep their relative order after the preferred ones.
  """
  @spec order([integer()], Graph.t(), [integer()]) :: [integer()]
  def order(skill_ids, graph, preferred \\ []) do
    ids = Enum.uniq(skill_ids)
    in_set = MapSet.new(ids)
    rank = rank_fun(ids, preferred)

    prerequisites =
      Map.new(ids, fn id ->
        {id, graph |> Graph.ancestors(id) |> Enum.filter(&MapSet.member?(in_set, &1))}
      end)

    dependents =
      Enum.reduce(prerequisites, Map.new(ids, &{&1, []}), fn {id, ancestors}, acc ->
        Enum.reduce(ancestors, acc, &Map.update!(&2, &1, fn list -> [id | list] end))
      end)

    sort_key =
      Map.new(ids, fn id ->
        effective = Enum.min([rank.(id) | Enum.map(dependents[id], rank)])
        {id, {effective, rank.(id)}}
      end)

    place(ids, prerequisites, sort_key, MapSet.new(), [])
  end

  defp place([], _prerequisites, _sort_key, _placed, acc), do: Enum.reverse(acc)

  defp place(remaining, prerequisites, sort_key, placed, acc) do
    next =
      remaining
      |> Enum.filter(fn id -> Enum.all?(prerequisites[id], &MapSet.member?(placed, &1)) end)
      |> Enum.min_by(&sort_key[&1])

    place(List.delete(remaining, next), prerequisites, sort_key, MapSet.put(placed, next), [
      next | acc
    ])
  end

  defp rank_fun(ids, preferred) do
    preferred_index = preferred |> Enum.uniq() |> Enum.with_index() |> Map.new()
    offset = map_size(preferred_index)
    fallback_index = ids |> Enum.with_index() |> Map.new()

    fn id -> Map.get_lazy(preferred_index, id, fn -> offset + fallback_index[id] end) end
  end

  @doc """
  The ids that moved between two orders of the same steps: everything outside
  their longest common subsequence. Moving one step to the front reports that
  step, not every step whose index shifted.
  """
  @spec moved([integer()], [integer()]) :: MapSet.t(integer())
  def moved(before, after_order) do
    kept = before |> lcs(after_order) |> MapSet.new()
    after_order |> MapSet.new() |> MapSet.difference(kept)
  end

  defp lcs(a, b) do
    b_list = Enum.with_index(b)
    empty_row = List.duplicate([], length(b) + 1)

    a
    |> Enum.reduce(empty_row, fn x, previous ->
      Enum.reduce(b_list, {[[]], previous}, fn {y, j}, {row, prev} ->
        [left | _] = row
        diagonal = Enum.at(prev, j)
        up = Enum.at(prev, j + 1)

        best =
          cond do
            x == y -> [x | diagonal]
            length(up) >= length(left) -> up
            true -> left
          end

        {[best | row], prev}
      end)
      |> elem(0)
      |> Enum.reverse()
    end)
    |> List.last()
    |> Enum.reverse()
  end

  @doc """
  Pairs `{skill_id, prerequisite_id}` where a skill is placed before a
  prerequisite that is also in `order`. An empty list means the order is valid.
  """
  @spec violations([integer()], Graph.t()) :: [{integer(), integer()}]
  def violations(order, graph) do
    position = order |> Enum.with_index() |> Map.new()

    for id <- order,
        ancestor_id <- Graph.ancestors(graph, id),
        Map.has_key?(position, ancestor_id),
        position[ancestor_id] > position[id],
        do: {id, ancestor_id}
  end
end
