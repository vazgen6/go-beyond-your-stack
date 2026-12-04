defmodule LearningPath.LLM.Anthropic do
  @moduledoc """
  A small client for the Anthropic Messages API that forces a single tool
  call, so replies come back as structured data rather than prose to parse.

  Configuration (`config :learning_path, #{inspect(__MODULE__)}`):

    * `:api_key` – read from `ANTHROPIC_API_KEY` in `config/runtime.exs`, never stored
    * `:model` – defaults to `#{inspect("claude-sonnet-4-5")}`, override with `ANTHROPIC_MODEL`
    * `:receive_timeout` – milliseconds to wait for a response
    * `:max_retries` – retries on transient failures (429, 5xx, timeouts)
    * `:req_options` – extra `Req` options; tests use `plug: {Req.Test, __MODULE__}`

  Every failure is returned as `{:error, reason}`; nothing raises.
  """

  @endpoint "https://api.anthropic.com/v1/messages"
  @api_version "2023-06-01"
  @default_model "claude-sonnet-4-5"

  @type error ::
          :missing_api_key
          | {:http_error, pos_integer(), String.t()}
          | {:transport_error, String.t()}
          | :no_tool_call

  @doc """
  Sends `messages` with `system` and forces a call to `tool`. Returns the
  tool's input map.
  """
  @spec call_tool(String.t(), [map()], map(), keyword()) :: {:ok, map()} | {:error, error()}
  def call_tool(system, messages, %{"name" => tool_name} = tool, opts \\ []) do
    config = Keyword.merge(Application.get_env(:learning_path, __MODULE__, []), opts)

    with {:ok, api_key} <- fetch_api_key(config) do
      body = %{
        model: Keyword.get(config, :model) || @default_model,
        max_tokens: Keyword.get(config, :max_tokens, 1024),
        system: system,
        messages: messages,
        tools: [tool],
        tool_choice: %{type: "tool", name: tool_name}
      }

      config
      |> request(api_key)
      |> Req.post(json: body)
      |> handle_response(tool_name)
    end
  end

  defp fetch_api_key(config) do
    case Keyword.get(config, :api_key) do
      key when is_binary(key) and key != "" -> {:ok, key}
      _ -> {:error, :missing_api_key}
    end
  end

  defp request(config, api_key) do
    Req.new(
      url: @endpoint,
      headers: [{"x-api-key", api_key}, {"anthropic-version", @api_version}],
      receive_timeout: Keyword.get(config, :receive_timeout, 25_000),
      retry: :transient,
      max_retries: Keyword.get(config, :max_retries, 2),
      retry_log_level: :warning
    )
    |> Req.merge(Keyword.get(config, :req_options, []))
  end

  defp handle_response(
         {:ok, %Req.Response{status: 200, body: %{"content" => content}}},
         tool_name
       ) do
    case Enum.find(content, &match?(%{"type" => "tool_use", "name" => ^tool_name}, &1)) do
      %{"input" => input} when is_map(input) -> {:ok, input}
      _ -> {:error, :no_tool_call}
    end
  end

  defp handle_response({:ok, %Req.Response{status: status, body: body}}, _tool_name) do
    {:error, {:http_error, status, error_message(body)}}
  end

  defp handle_response({:error, exception}, _tool_name) do
    {:error, {:transport_error, Exception.message(exception)}}
  end

  defp error_message(%{"error" => %{"message" => message}}) when is_binary(message), do: message
  defp error_message(body) when is_binary(body) and body != "", do: String.slice(body, 0, 200)
  defp error_message(_body), do: "unexpected response"

  @doc "A short, user-facing explanation of an error from `call_tool/4`."
  @spec describe_error(term()) :: String.t()
  def describe_error(:missing_api_key), do: "ANTHROPIC_API_KEY is not set"
  def describe_error(:simulated_outage), do: "simulated outage"
  def describe_error(:no_tool_call), do: "the model answered without the expected structure"
  def describe_error(:invalid_reply), do: "the model's reply was malformed"
  def describe_error({:http_error, 401, _}), do: "the API key was rejected"
  def describe_error({:http_error, 429, _}), do: "rate limited by the API"
  def describe_error({:http_error, status, message}), do: "API error #{status}: #{message}"
  def describe_error({:transport_error, message}), do: "network problem: #{message}"
  def describe_error({:exit, _}), do: "the request crashed or timed out"
  def describe_error(other), do: inspect(other)
end
