defmodule LearningPath.PathsTest do
  use LearningPath.DataCase, async: true

  import LearningPath.Fixtures

  alias LearningPath.{Goals, Paths, Profiles}

  setup do
    graph = import_graph!()

    profile =
      planned_profile_fixture(graph, [{"JavaScript", 4}], %{
        goal_kind: :stack,
        goal_skill_id: skill_id(graph, "Angular")
      })

    %{graph: graph, profile: profile}
  end

  test "plans one step per missing skill, prerequisites first", %{profile: profile} do
    assert step_names(profile) == ["TypeScript", "Angular"]
    assert [%{kind: :planned}] = Paths.list_events(profile)
  end

  test "ticking every checkpoint completes the step and raises the profile level", ctx do
    [step | _] = Paths.list_steps(ctx.profile)
    last = length(step.checkpoints) - 1

    step =
      Enum.reduce(0..(last - 1)//1, step, fn index, step ->
        {:ok, step, :progress} = Paths.toggle_checkpoint(ctx.profile, step, index)
        step
      end)

    assert {:ok, step, :completed} = Paths.toggle_checkpoint(ctx.profile, step, last)
    assert step.status == :done
    assert Profiles.levels(ctx.profile)[skill_id(ctx.graph, "TypeScript")] == step.target_level

    assert Paths.next_step(Paths.list_steps(ctx.profile)).skill.name == "Angular"

    assert {:ok, _step, :reopened} = Paths.toggle_checkpoint(ctx.profile, step, last)
    refute Map.has_key?(Profiles.levels(ctx.profile), skill_id(ctx.graph, "TypeScript"))
  end

  test "changing the goal keeps completed steps and reports the changes", ctx do
    [typescript | _] = Paths.list_steps(ctx.profile)
    {:ok, _, :completed} = Paths.complete_step(ctx.profile, typescript)

    {:ok, profile} =
      Goals.set_goal(ctx.profile, %{
        goal_kind: :stack,
        goal_skill_id: skill_id(ctx.graph, "Next.js")
      })

    {:ok, changes} = Paths.sync(profile)

    assert changes == %{
             added: ["Node.js", "Next.js"],
             removed: ["Angular"],
             satisfied: [],
             kept_done: 1
           }

    assert step_names(profile) == ["TypeScript", "Node.js", "Next.js"]
    assert [%{kind: :replanned, summary: summary} | _] = Paths.list_events(profile)
    assert summary =~ "Your 1 completed steps are kept"
  end

  test "raising a skill in the profile marks its step done", ctx do
    {:ok, _} =
      Profiles.put_skill(ctx.profile, %{
        skill_id: skill_id(ctx.graph, "TypeScript"),
        level: 3,
        years: 1
      })

    assert {:ok, %{satisfied: ["TypeScript"]}} = Paths.sync(ctx.profile)
    assert [%{status: :done}, %{status: :todo}] = Paths.list_steps(ctx.profile)
  end

  test "sync keeps a user-agreed order for new and existing steps", ctx do
    {:ok, _} = Goals.add_requirement(ctx.profile, skill_id(ctx.graph, "Docker"), 2)
    {:ok, _} = Paths.sync(ctx.profile)
    assert step_names(ctx.profile) == ["TypeScript", "Angular", "Docker"]

    ids = Enum.map(~w(Docker TypeScript Angular), &skill_id(ctx.graph, &1))
    {:ok, _} = Paths.reorder(ctx.profile, ids, "Docker first")

    {:ok, _} = Goals.add_requirement(ctx.profile, skill_id(ctx.graph, "Git"), 2)
    {:ok, _} = Paths.sync(ctx.profile)
    assert step_names(ctx.profile) == ["Docker", "TypeScript", "Angular", "Git"]
  end

  test "reorder rejects orders that break the skill graph or miss steps", ctx do
    angular_first = Enum.map(~w(Angular TypeScript), &skill_id(ctx.graph, &1))
    assert {:error, {:violations, [_]}} = Paths.reorder(ctx.profile, angular_first, "nope")

    assert {:error, :stale_order} =
             Paths.reorder(ctx.profile, [skill_id(ctx.graph, "Angular")], "nope")
  end
end
