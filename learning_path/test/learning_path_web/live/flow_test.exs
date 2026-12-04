defmodule LearningPathWeb.FlowTest do
  use LearningPathWeb.ConnCase

  import Phoenix.LiveViewTest
  import LearningPath.Fixtures

  alias LearningPath.{Goals, Paths, Profiles}

  setup do
    %{graph: import_graph!()}
  end

  test "creating a profile leads to the skills page", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    assert {:error, {:live_redirect, %{to: "/profiles/" <> _}}} =
             view
             |> form("#profile-form", profile: %{name: "Grace", years_experience: 8})
             |> render_submit()
  end

  test "skills and goal: add a skill, set a goal, land on the gap", %{conn: conn, graph: graph} do
    profile = profile_fixture()
    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}")

    view
    |> form("#add-skill-form",
      skill: %{skill_id: skill_id(graph, "JavaScript"), level: 4, years: 5}
    )
    |> render_submit()

    assert has_element?(view, "#owned-skill-#{skill_id(graph, "JavaScript")}")

    view |> element("#goal-form") |> render_change(%{profile: %{goal_kind: "stack"}})

    assert {:error, {:live_redirect, %{to: to}}} =
             view
             |> form("#goal-form",
               profile: %{goal_kind: "stack", goal_skill_id: skill_id(graph, "Angular")}
             )
             |> render_submit()

    assert to == ~p"/profiles/#{profile}/gap"

    {:ok, gap, _html} = live(conn, to)
    assert has_element?(gap, "#missing-#{skill_id(graph, "TypeScript")}")
    assert has_element?(gap, "#covered-#{skill_id(graph, "JavaScript")}")
  end

  test "gap: removing and restoring a skill updates the path", %{conn: conn, graph: graph} do
    profile = planned_profile_fixture(graph, [], %{goal_kind: :role, goal_role: "devops"})
    grafana = Enum.find(Goals.list_requirements(profile), &(&1.skill.name == "Grafana"))

    {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/gap")
    view |> element("#missing-#{grafana.skill_id} button", "Remove") |> render_click()

    assert has_element?(view, "#excluded-#{grafana.skill_id}")
    refute "Grafana" in step_names(profile)

    view |> element("#excluded-#{grafana.skill_id} button") |> render_click()
    assert "Grafana" in step_names(profile)
  end

  describe "path" do
    setup %{graph: graph} do
      profile =
        planned_profile_fixture(graph, [{"JavaScript", 4}], %{
          goal_kind: :stack,
          goal_skill_id: skill_id(graph, "Angular")
        })

      {:ok, _} = Goals.add_requirement(profile, skill_id(graph, "Docker"), 2)
      {:ok, _} = Paths.sync(profile)
      %{profile: profile}
    end

    test "ticking every checkpoint completes the step and names the next one", ctx do
      {:ok, view, _html} = live(ctx.conn, ~p"/profiles/#{ctx.profile}/path")
      [step | _] = Paths.list_steps(ctx.profile)

      html =
        Enum.reduce(0..(length(step.checkpoints) - 1), nil, fn index, _ ->
          view |> element("#checkpoint-#{step.id}-#{index}") |> render_click()
        end)

      assert html =~ "TypeScript done. Next up: Angular."
      assert Profiles.levels(ctx.profile)[step.skill_id] == step.target_level
    end

    test "the offline coach argues, and an applied proposal reorders the path", ctx do
      {:ok, view, _html} = live(ctx.conn, ~p"/profiles/#{ctx.profile}/path")

      view
      |> form("#coach-form", message: %{content: "Angular first"})
      |> render_submit()

      html = render_async(view)
      assert html =~ "Angular can&#39;t go any earlier: it builds on TypeScript"
      assert html =~ "ANTHROPIC_API_KEY is not set"

      view
      |> form("#coach-form", message: %{content: "Docker before TypeScript"})
      |> render_submit()

      render_async(view)

      [_, reply] =
        Enum.filter(LearningPath.Coach.list_messages(ctx.profile), &(&1.role == :coach))

      view |> element("#apply-#{reply.id}") |> render_click()
      assert step_names(ctx.profile) == ["Docker", "TypeScript", "Angular"]
      assert has_element?(view, "#proposal-#{reply.id}", "Applied to your path")
    end
  end
end
