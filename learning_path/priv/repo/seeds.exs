# Loads the skill graph from priv/skills.json. Safe to run more than once:
#
#     mix run priv/repo/seeds.exs
{count, _} = LearningPath.Skills.import_graph()
IO.puts("Imported #{count} skills into the graph")
