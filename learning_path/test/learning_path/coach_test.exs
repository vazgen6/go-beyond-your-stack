defmodule LearningPath.CoachTest do
  use LearningPath.DataCase, async: true

  import LearningPath.Fixtures

  alias LearningPath.{Coach, Goals, Paths}
  alias LearningPath.LLM.Anthropic

  setup do
    graph = import_graph!()

    profile =
      planned_profile_fixture(graph, [{"JavaScript", 4}], %{
        goal_kind: :stack,
        goal_skill_id: skill_id(graph, "Angular")
      })

    {:ok, _} = Goals.add_requirement(profile, skill_id(graph, "Docker"), 2)
    {:ok, _} = Paths.sync(profile)

    %{graph: graph, profile: profile}
  end

  defp ask(profile, text, opts \\ []) do
    {:ok, _} = Coach.post_user_message(profile, %{content: text})
    {:ok, reply} = Coach.reply(profile, opts)
    reply
  end

  defp stub_llm(input) do
    Req.Test.stub(Anthropic, fn conn ->
      Req.Test.json(conn, %{
        "content" => [%{"type" => "tool_use", "name" => "respond", "input" => input}]
      })
    end)
  end

  test "uses the LLM's argument and a valid proposed order", %{profile: profile, graph: graph} do
    stub_llm(%{
      "verdict" => "agree",
      "reply" => "With six years behind you, containers first makes sense.",
      "proposed_order" => ["Docker", "TypeScript", "Angular"]
    })

    reply = ask(profile, "Docker first, I deploy daily", api_key: "test-key")

    assert reply.source == :llm
    assert reply.verdict == :agree
    assert reply.proposal == Enum.map(~w(Docker TypeScript Angular), &skill_id(graph, &1))
    assert reply.proposal_status == :pending

    assert {:ok, _steps} = Coach.apply_proposal(profile, reply)
    assert step_names(profile) == ["Docker", "TypeScript", "Angular"]
    assert [%{kind: :reordered} | _] = Paths.list_events(profile)
  end

  test "corrects an LLM order that breaks the skill graph", %{profile: profile, graph: graph} do
    stub_llm(%{
      "verdict" => "agree",
      "reply" => "Sure, Angular first!",
      "proposed_order" => ["Angular", "Docker", "TypeScript"]
    })

    reply = ask(profile, "Angular first", api_key: "test-key")

    assert reply.source == :llm
    assert reply.proposal == nil
    assert reply.content =~ "Angular after TypeScript is required, so the order stays as it is"

    stub_llm(%{
      "verdict" => "compromise",
      "reply" => "Docker and Angular first.",
      "proposed_order" => ["Docker", "Angular", "TypeScript"]
    })

    reply = ask(profile, "Fine, Docker then Angular", api_key: "test-key")

    assert reply.proposal == Enum.map(~w(Docker TypeScript Angular), &skill_id(graph, &1))
    assert reply.content =~ "so I adjusted it"
  end

  test "falls back to the rules when the API fails", %{profile: profile} do
    Req.Test.stub(Anthropic, fn conn ->
      conn |> Plug.Conn.put_status(500) |> Req.Test.json(%{"error" => %{"message" => "boom"}})
    end)

    reply = ask(profile, "Docker before TypeScript", api_key: "test-key")

    assert reply.source == :rules
    assert reply.error == "API error 500: boom"
    assert reply.verdict == :agree
    assert reply.proposal_status == :pending
  end

  test "falls back when the model returns a malformed reply", %{profile: profile} do
    stub_llm(%{"verdict" => "maybe"})

    reply = ask(profile, "Docker first", api_key: "test-key")
    assert reply.source == :rules
    assert reply.error =~ "malformed"
  end

  test "falls back without an API key, and in offline mode", %{profile: profile} do
    assert %{source: :rules, error: "ANTHROPIC_API_KEY is not set"} = ask(profile, "Docker first")

    assert %{source: :rules, error: "simulated outage"} =
             ask(profile, "Docker first", offline: true)
  end

  test "sends the conversation and the path to the model", %{profile: profile} do
    test_pid = self()

    Req.Test.stub(Anthropic, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(test_pid, {:request, Jason.decode!(body)})

      Req.Test.json(conn, %{
        "content" => [
          %{
            "type" => "tool_use",
            "name" => "respond",
            "input" => %{"verdict" => "explain", "reply" => "Because."}
          }
        ]
      })
    end)

    ask(profile, "Why TypeScript first?", api_key: "test-key")

    assert_receive {:request, %{"system" => system, "messages" => [%{"role" => "user"}]}}
    assert system =~ "Angular → after TypeScript"
    assert system =~ "1. TypeScript"
  end

  test "a proposal goes stale when the path changed", %{profile: profile, graph: graph} do
    reply = ask(profile, "Docker first", offline: true)

    {:ok, _} = Goals.add_requirement(profile, skill_id(graph, "Git"), 2)
    {:ok, _} = Paths.sync(profile)

    assert {:error, :stale_order} = Coach.apply_proposal(profile, reply)
    assert Coach.get_message!(profile, reply.id).proposal_status == :stale
  end
end
