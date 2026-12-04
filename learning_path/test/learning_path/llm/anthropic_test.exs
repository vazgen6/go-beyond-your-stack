defmodule LearningPath.LLM.AnthropicTest do
  use ExUnit.Case, async: true

  alias LearningPath.LLM.Anthropic

  @tool %{"name" => "respond", "input_schema" => %{"type" => "object"}}
  @messages [%{role: "user", content: "hi"}]

  defp call(opts \\ []),
    do:
      Anthropic.call_tool("system", @messages, @tool, Keyword.put_new(opts, :api_key, "test-key"))

  defp tool_use(input),
    do: %{"content" => [%{"type" => "tool_use", "name" => "respond", "input" => input}]}

  test "returns the forced tool call's input and sends the expected request" do
    Req.Test.stub(Anthropic, fn conn ->
      assert ["test-key"] = Plug.Conn.get_req_header(conn, "x-api-key")
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      body = Jason.decode!(body)
      assert body["tool_choice"] == %{"type" => "tool", "name" => "respond"}
      assert body["system"] == "system"

      Req.Test.json(conn, tool_use(%{"verdict" => "agree"}))
    end)

    assert {:ok, %{"verdict" => "agree"}} = call()
  end

  test "missing API key fails before any request" do
    assert {:error, :missing_api_key} = call(api_key: nil)
  end

  test "HTTP errors carry the API's message" do
    Req.Test.stub(Anthropic, fn conn ->
      conn
      |> Plug.Conn.put_status(529)
      |> Req.Test.json(%{"error" => %{"message" => "Overloaded"}})
    end)

    assert {:error, {:http_error, 529, "Overloaded"}} = call()
  end

  test "a reply without the tool call is an error" do
    Req.Test.stub(Anthropic, fn conn ->
      Req.Test.json(conn, %{"content" => [%{"type" => "text", "text" => "hello"}]})
    end)

    assert {:error, :no_tool_call} = call()
  end

  test "transport errors are returned, not raised" do
    Req.Test.stub(Anthropic, &Req.Test.transport_error(&1, :timeout))

    assert {:error, {:transport_error, message}} = call()
    assert message =~ "timeout"
  end

  test "retries transient failures" do
    {:ok, attempts} = Agent.start_link(fn -> 0 end)

    Req.Test.stub(Anthropic, fn conn ->
      case Agent.get_and_update(attempts, &{&1, &1 + 1}) do
        0 -> conn |> Plug.Conn.put_status(503) |> Req.Test.json(%{})
        _ -> Req.Test.json(conn, tool_use(%{"ok" => true}))
      end
    end)

    assert {:ok, %{"ok" => true}} =
             call(
               max_retries: 1,
               req_options: [plug: {Req.Test, Anthropic}, retry_delay: fn _ -> 0 end]
             )

    assert Agent.get(attempts, & &1) == 2
  end

  test "describe_error/1 explains failures in plain words" do
    assert Anthropic.describe_error(:missing_api_key) == "ANTHROPIC_API_KEY is not set"
    assert Anthropic.describe_error({:http_error, 401, "bad"}) == "the API key was rejected"
  end
end
