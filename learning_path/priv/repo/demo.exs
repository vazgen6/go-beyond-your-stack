# Creates a demo profile: a frontend developer moving into backend Node.js work.
#
#     mix run priv/repo/demo.exs
alias LearningPath.{Goals, Paths, Profiles, Skills}

LearningPath.Skills.import_graph()
graph = Skills.graph()
id = fn name -> Skills.Graph.find_by_name(graph, name).id end

{:ok, profile} = Profiles.create_profile(%{name: "Sam (frontend → backend)", years_experience: 5})

for {name, level, years} <- [
      {"JavaScript", 4, 5},
      {"React.js", 4, 4},
      {"HTML", 4, 5},
      {"CSS", 3, 5},
      {"Git", 3, 5},
      {"SQL", 1, 1}
    ] do
  {:ok, _} = Profiles.put_skill(profile, %{skill_id: id.(name), level: level, years: years})
end

{:ok, profile} = Goals.set_goal(profile, %{goal_kind: :role, goal_role: "backend-node"})
{:ok, _} = Paths.sync(profile)

IO.puts("Demo profile ready: http://localhost:4000/profiles/#{profile.id}/path")
