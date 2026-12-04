defmodule LearningPath.Goals.SkillDetectorTest do
  use ExUnit.Case, async: true

  alias LearningPath.Goals.SkillDetector
  alias LearningPath.Skills.Skill

  @skills Enum.map(
            ~w(Java JavaScript SQL PostgreSQL Node.js API C++ C# .NET) ++ ["REST API", "AI"],
            &%Skill{name: &1}
          )

  defp names(text), do: text |> SkillDetector.detect(@skills) |> Enum.map(& &1.name)

  test "finds skills in the order they are mentioned" do
    assert names("A Node.js service on PostgreSQL, later some Java") ==
             ["Node.js", "PostgreSQL", "Java"]
  end

  test "does not match a skill inside a longer word" do
    assert names("JavaScript and PostgreSQL") == ["JavaScript", "PostgreSQL"]
  end

  test "handles names with punctuation" do
    assert names("Port the C++ engine to C# on .NET") == ["C++", "C#", ".NET"]
  end

  test "prefers the longest name at the same spot" do
    assert names("Expose a REST API, add AI") == ["REST API", "AI"]
  end

  test "is case-insensitive and tolerates trailing punctuation" do
    assert names("built with node.js.") == ["Node.js"]
  end
end
