defmodule LearningPath.Coach.Prompt do
  @moduledoc "Builds the system prompt, message history and tool schema for the coach."

  alias LearningPath.Coach.Message
  alias LearningPath.Goals
  alias LearningPath.Paths.Step
  alias LearningPath.Profiles.{Profile, ProfileSkill}

  @history_limit 12

  @tool %{
    "name" => "respond",
    "description" => "Reply to the developer about the order of their learning path.",
    "input_schema" => %{
      "type" => "object",
      "properties" => %{
        "verdict" => %{
          "type" => "string",
          "enum" => ["agree", "disagree", "compromise", "explain"],
          "description" =>
            "agree: their change is good; disagree: keep the current order; " <>
              "compromise: a different change than asked; explain: no change discussed."
        },
        "reply" => %{
          "type" => "string",
          "description" => "What you say to the developer. Under 120 words, plain text."
        },
        "proposed_order" => %{
          "type" => "array",
          "items" => %{"type" => "string"},
          "description" =>
            "Only when you agree or compromise: every unfinished step name, in the new order."
        }
      },
      "required" => ["verdict", "reply"]
    }
  }

  def tool, do: @tool

  @spec system(Profile.t(), [Step.t()], [{String.t(), String.t()}]) :: String.t()
  def system(%Profile{} = profile, steps, prerequisite_pairs) do
    {done, todo} = Enum.split_with(steps, &Step.done?/1)

    """
    You are a learning coach with strong, reasoned opinions about the ORDER of a
    developer's learning path. The developer will challenge the order. Argue with
    them honestly:
    - Push back when their order would hurt learning: a framework before its
      language, skipping foundations the goal relies on, or front-loading
      something that only pays off late.
    - Concede when they give a good reason: prior experience in a similar stack,
      a deadline, a project that needs it now, motivation.
    - When you partly agree, offer a compromise order.
    - Be concise, specific to their skills and goal, and a little opinionated.
      No bullet lists, no markdown.

    Hard rules you must never break (skill → must come after):
    #{format_pairs(prerequisite_pairs)}

    Developer: #{profile.years_experience} years of experience.
    Known skills: #{format_skills(profile.skills)}
    Goal: #{Goals.goal_title(profile) || "not set"}

    Completed steps: #{format_names(done)}
    Unfinished steps in current order:
    #{format_todo(todo)}

    Always answer by calling the `respond` tool. When you propose an order, list
    every unfinished step name exactly as written above.
    """
  end

  @doc "The last turns of the conversation as Anthropic messages, starting with a user turn."
  @spec messages([Message.t()]) :: [map()]
  def messages(history) do
    history
    |> Enum.take(-@history_limit)
    |> Enum.drop_while(&(&1.role != :user))
    |> Enum.map(fn
      %Message{role: :user, content: content} -> %{role: "user", content: content}
      %Message{role: :coach, content: content} -> %{role: "assistant", content: content}
    end)
  end

  defp format_pairs([]), do: "- none on the remaining steps"

  defp format_pairs(pairs),
    do:
      Enum.map_join(pairs, "\n", fn {skill, prerequisite} ->
        "- #{skill} → after #{prerequisite}"
      end)

  defp format_skills([]), do: "none listed"

  defp format_skills(skills) do
    Enum.map_join(skills, ", ", fn %ProfileSkill{skill: skill, level: level, years: years} ->
      "#{skill.name} (#{ProfileSkill.level_label(level)}, #{years}y)"
    end)
  end

  defp format_names([]), do: "none"
  defp format_names(steps), do: Enum.map_join(steps, ", ", & &1.skill.name)

  defp format_todo([]), do: "- none"

  defp format_todo(todo) do
    todo
    |> Enum.with_index(1)
    |> Enum.map_join("\n", fn {step, n} ->
      "#{n}. #{step.skill.name} (level #{step.from_level} → #{step.target_level})"
    end)
  end
end
