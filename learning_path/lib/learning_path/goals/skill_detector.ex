defmodule LearningPath.Goals.SkillDetector do
  @moduledoc """
  Finds skill-graph names mentioned in free text, such as a project description
  or a chat message, in the order they appear.

  Matching is case-insensitive and respects word boundaries that suit skill
  names like "C++", ".NET", "Node.js" and "C#".
  """
  alias LearningPath.Skills.Graph

  @spec detect(String.t(), Graph.t() | [LearningPath.Skills.Skill.t()]) :: [
          LearningPath.Skills.Skill.t()
        ]
  def detect(text, %Graph{} = graph), do: detect(text, Graph.skills(graph))

  def detect(text, skills) when is_binary(text) and is_list(skills) do
    skills
    |> Enum.flat_map(fn skill ->
      case Regex.run(pattern(skill.name), text, return: :index) do
        [{index, length}] -> [{index, -length, skill}]
        nil -> []
      end
    end)
    |> Enum.sort()
    |> drop_overlaps()
  end

  # "Node.js" also contains "JS"-like shorter names; keep the longest match at each spot.
  defp drop_overlaps(matches) do
    {kept, _} =
      Enum.reduce(matches, {[], -1}, fn {index, neg_length, skill}, {kept, covered_until} ->
        if index < covered_until do
          {kept, covered_until}
        else
          {[skill | kept], index - neg_length}
        end
      end)

    Enum.reverse(kept)
  end

  defp pattern(name) do
    Regex.compile!("(?<![\\w.#+])" <> Regex.escape(name) <> "(?![\\w#+]|\\.\\w)", "iu")
  end
end
