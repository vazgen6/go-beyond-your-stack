defmodule LearningPath.Paths.PlannerTest do
  use ExUnit.Case, async: true

  alias LearningPath.Paths.Planner
  alias LearningPath.Skills.{Graph, Skill}

  # JavaScript -> TypeScript -> Angular, and a standalone Docker.
  @graph Graph.new([
           %Skill{id: 1, name: "JavaScript", parent_id: nil},
           %Skill{id: 2, name: "TypeScript", parent_id: 1},
           %Skill{id: 3, name: "Angular", parent_id: 2},
           %Skill{id: 4, name: "Docker", parent_id: nil}
         ])

  test "puts prerequisites before the skills that build on them" do
    assert Planner.order([3, 2, 4, 1], @graph) == [1, 2, 3, 4]
  end

  test "keeps the preferred order where the graph allows it" do
    assert Planner.order([1, 2, 3, 4], @graph, [4, 1, 2, 3]) == [4, 1, 2, 3]
  end

  test "pulls prerequisites forward when a dependent skill is wanted early" do
    assert Planner.order([1, 2, 3, 4], @graph, [3, 4, 1, 2]) == [1, 2, 3, 4]
    assert Planner.order([2, 3, 4], @graph, [4, 3, 2]) == [4, 2, 3]
  end

  test "skills not in the preferred list go after it, in their original order" do
    assert Planner.order([4, 1, 2], @graph, [2]) == [1, 2, 4]
  end

  test "only enforces prerequisites that are on the path" do
    assert Planner.order([3, 4], @graph, [3, 4]) == [3, 4]
  end

  test "violations/2 lists skills placed before their prerequisites" do
    assert Planner.violations([1, 2, 3, 4], @graph) == []
    assert Planner.violations([3, 1, 2], @graph) |> Enum.sort() == [{3, 1}, {3, 2}]
  end

  test "the planned order never has violations" do
    for preferred <- permutations([1, 2, 3, 4]) do
      assert [1, 2, 3, 4] |> Planner.order(@graph, preferred) |> Planner.violations(@graph) == []
    end
  end

  test "moved/2 reports only the steps that changed place" do
    assert Planner.moved([1, 2, 3, 4], [4, 1, 2, 3]) == MapSet.new([4])
    assert Planner.moved([1, 2, 3, 4], [1, 2, 3, 4]) == MapSet.new()
    assert Planner.moved([1, 2, 3, 4], [2, 1, 4, 3]) |> MapSet.size() == 2
  end

  defp permutations([]), do: [[]]
  defp permutations(list), do: for(x <- list, rest <- permutations(list -- [x]), do: [x | rest])
end
