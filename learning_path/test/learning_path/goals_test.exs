defmodule LearningPath.GoalsTest do
  use LearningPath.DataCase, async: true

  import LearningPath.Fixtures

  alias LearningPath.Goals
  alias LearningPath.Goals.Roles
  alias LearningPath.Profiles

  setup do
    %{graph: import_graph!()}
  end

  test "every role skill exists in the skill graph", %{graph: graph} do
    for role <- Roles.all(), {name, _level} <- role.skills do
      assert LearningPath.Skills.Graph.find_by_name(graph, name), "#{role.title}: #{name}"
    end
  end

  describe "set_goal/2" do
    test "a stack goal requires the skill and its ancestors", %{graph: graph} do
      profile = profile_fixture()

      {:ok, profile} =
        Goals.set_goal(profile, %{goal_kind: :stack, goal_skill_id: skill_id(graph, "Angular")})

      assert Goals.goal_title(profile) == "Learn Angular"

      assert profile |> Goals.list_requirements() |> Enum.map(&{&1.skill.name, &1.origin}) == [
               {"JavaScript", :prerequisite},
               {"TypeScript", :prerequisite},
               {"Angular", :goal}
             ]
    end

    test "a project goal detects skills from the description" do
      profile = profile_fixture()

      {:ok, profile} =
        Goals.set_goal(profile, %{
          goal_kind: :project,
          goal_description: "A Laravel shop with Redis caching, deployed with Docker"
        })

      names = profile |> Goals.list_requirements() |> Enum.map(& &1.skill.name)
      assert names == ["PHP", "Laravel", "Redis", "Docker"]
    end

    test "validates the goal target" do
      assert {:error, changeset} = Goals.set_goal(profile_fixture(), %{goal_kind: :role})
      assert "pick a role" in errors_on(changeset).goal_role
    end

    test "keeps removals and manual additions when the goal changes", %{graph: graph} do
      profile = profile_fixture()
      {:ok, profile} = Goals.set_goal(profile, %{goal_kind: :role, goal_role: "backend-node"})

      redis = Enum.find(Goals.list_requirements(profile), &(&1.skill.name == "Redis"))
      {:ok, _} = Goals.remove_requirement(redis)
      {:ok, _} = Goals.add_requirement(profile, skill_id(graph, "GraphQL"), 3)

      {:ok, profile} = Goals.set_goal(profile, %{goal_kind: :role, goal_role: "frontend-react"})
      requirements = Map.new(Goals.list_requirements(profile), &{&1.skill.name, &1})

      assert requirements["GraphQL"].origin == :manual
      refute Map.has_key?(requirements, "Redis")
      refute Map.has_key?(requirements, "Express.js")

      {:ok, profile} = Goals.set_goal(profile, %{goal_kind: :role, goal_role: "backend-node"})
      redis = Enum.find(Goals.list_requirements(profile), &(&1.skill.name == "Redis"))
      refute redis.excluded
    end
  end

  describe "gap/1" do
    test "splits requirements into missing, covered and excluded", %{graph: graph} do
      profile = profile_fixture()

      {:ok, _} =
        Profiles.put_skill(profile, %{skill_id: skill_id(graph, "JavaScript"), level: 4, years: 5})

      {:ok, _} =
        Profiles.put_skill(profile, %{skill_id: skill_id(graph, "TypeScript"), level: 1, years: 1})

      {:ok, profile} =
        Goals.set_goal(profile, %{goal_kind: :stack, goal_skill_id: skill_id(graph, "Angular")})

      %{missing: missing, covered: covered} = Goals.gap(profile)

      assert Enum.map(covered, & &1.skill.name) == ["JavaScript"]

      assert Enum.map(missing, &{&1.skill.name, &1.current_level, &1.target_level}) ==
               [{"TypeScript", 1, 2}, {"Angular", 0, 3}]
    end

    test "manual additions pull in missing ancestors", %{graph: graph} do
      profile = profile_fixture()
      {:ok, _} = Goals.add_requirement(profile, skill_id(graph, "Next.js"), 3)

      assert profile |> Goals.list_requirements() |> Enum.map(& &1.skill.name) ==
               ["JavaScript", "Node.js", "Next.js"]
    end
  end
end
