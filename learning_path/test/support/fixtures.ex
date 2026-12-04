defmodule LearningPath.Fixtures do
  @moduledoc "Test data built on the real skill graph from `priv/skills.json`."

  alias LearningPath.{Goals, Paths, Profiles, Skills}

  def import_graph! do
    Skills.import_graph()
    Skills.graph()
  end

  def skill_id(graph, name), do: Skills.Graph.find_by_name(graph, name).id

  def profile_fixture(attrs \\ %{}) do
    {:ok, profile} =
      attrs
      |> Enum.into(%{name: "Ada", years_experience: 6})
      |> Profiles.create_profile()

    Profiles.get_profile!(profile.id)
  end

  @doc "A profile with the given `{skill_name, level}` pairs and goal, with its path planned."
  def planned_profile_fixture(graph, skills, goal) do
    profile = profile_fixture()

    for {name, level} <- skills do
      {:ok, _} =
        Profiles.put_skill(profile, %{skill_id: skill_id(graph, name), level: level, years: 2})
    end

    {:ok, profile} = Goals.set_goal(profile, goal)
    {:ok, _changes} = Paths.sync(profile)
    Profiles.get_profile!(profile.id)
  end

  def step_names(profile), do: profile |> Paths.list_steps() |> Enum.map(& &1.skill.name)
end
