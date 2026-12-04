defmodule LearningPath.Coach do
  @moduledoc """
  The agent feature: a coach that argues with the developer about the order
  of their learning path.

  The LLM argues; the skill graph decides. Every order the LLM proposes goes
  through `Referee.settle/3`, so a confident but wrong model can never break a
  prerequisite. When the LLM call fails, for any reason, the rule-based
  referee answers instead and the reply records why.
  """
  import Ecto.Query
  require Logger

  alias LearningPath.Coach.{Message, Prompt, Referee}
  alias LearningPath.LLM.Anthropic
  alias LearningPath.Paths
  alias LearningPath.Paths.{Planner, Step}
  alias LearningPath.Profiles.Profile
  alias LearningPath.Repo
  alias LearningPath.Skills
  alias LearningPath.Skills.Graph

  @verdicts ~w(agree disagree compromise explain)

  def list_messages(%Profile{id: profile_id}) do
    Repo.all(
      from m in Message,
        where: m.profile_id == ^profile_id,
        order_by: [asc: m.inserted_at, asc: m.id]
    )
  end

  def change_user_message(attrs \\ %{}), do: Message.user_changeset(%Message{}, attrs)

  @doc "Whether an API key is configured. Without one, every reply comes from the rules."
  def llm_configured? do
    case Application.get_env(:learning_path, Anthropic, [])[:api_key] do
      key when is_binary(key) and key != "" -> true
      _ -> false
    end
  end

  def post_user_message(%Profile{id: profile_id}, attrs) do
    %Message{profile_id: profile_id}
    |> Message.user_changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Produces and stores the coach's answer to the latest user message.

  Options:
    * `:offline` – skip the LLM and use the rule-based referee. `true` means a
      simulated outage; any other value is recorded as the reason.
    * any `LearningPath.LLM.Anthropic` option, passed through
  """
  @spec reply(Profile.t(), keyword()) :: {:ok, Message.t()}
  def reply(%Profile{} = profile, opts \\ []) do
    {offline, llm_opts} = Keyword.pop(opts, :offline, false)

    history = list_messages(profile)
    steps = Paths.list_steps(profile)
    graph = Skills.graph()
    todo = for step <- steps, not Step.done?(step), do: step.skill
    %Message{role: :user, content: question} = List.last(history)

    attrs =
      cond do
        todo == [] ->
          %{
            verdict: :explain,
            source: :rules,
            content: "Every step is done, so there is nothing left to reorder. Pick a new goal!"
          }

        offline == true ->
          offline_reply(question, todo, graph, :simulated_outage)

        offline ->
          offline_reply(question, todo, graph, offline)

        true ->
          case ask_llm(profile, history, steps, graph, llm_opts) do
            {:ok, answer} -> settle_answer(answer, todo, graph)
            {:error, reason} -> offline_reply(question, todo, graph, reason)
          end
      end

    %Message{profile_id: profile.id}
    |> Message.coach_changeset(attrs)
    |> Repo.insert()
  end

  defp ask_llm(profile, history, steps, graph, opts) do
    system = Prompt.system(profile, steps, Paths.prerequisite_pairs(steps, graph))

    with {:ok, input} <-
           Anthropic.call_tool(system, Prompt.messages(history), Prompt.tool(), opts) do
      parse_answer(input)
    end
  end

  defp parse_answer(%{"verdict" => verdict, "reply" => reply} = input)
       when verdict in @verdicts and is_binary(reply) and reply != "" do
    names = Map.get(input, "proposed_order")

    {:ok,
     %{
       verdict: String.to_existing_atom(verdict),
       content: String.trim(reply),
       requested: if(is_list(names), do: Enum.filter(names, &is_binary/1), else: [])
     }}
  end

  defp parse_answer(_input), do: {:error, :invalid_reply}

  defp settle_answer(answer, todo, graph) do
    current = Enum.map(todo, & &1.id)
    by_name = Map.new(todo, &{String.downcase(&1.name), &1.id})
    requested = for name <- answer.requested, id = by_name[String.downcase(name)], do: id

    {outcome, order} = Referee.settle(requested, current, graph)
    proposal = if outcome == :unchanged, do: nil, else: order

    note =
      if requested != [] do
        requested |> Enum.concat(current) |> Enum.uniq() |> correction_note(outcome, graph)
      end

    %{
      verdict: answer.verdict,
      source: :llm,
      content: [answer.content, note] |> Enum.reject(&is_nil/1) |> Enum.join("\n\n"),
      proposal: proposal
    }
  end

  defp correction_note(literal_order, outcome, graph) do
    case Planner.violations(literal_order, graph) do
      [] ->
        nil

      violations ->
        pairs =
          Enum.map_join(violations, ", ", fn {skill, prerequisite} ->
            "#{Graph.name(graph, skill)} after #{Graph.name(graph, prerequisite)}"
          end)

        consequence =
          if outcome == :unchanged, do: "so the order stays as it is", else: "so I adjusted it"

        "Checked against the skill graph: #{pairs} is required, #{consequence}."
    end
  end

  defp offline_reply(question, todo, graph, reason) do
    Logger.warning("Coach falling back to rules: #{inspect(reason)}")
    reply = Referee.respond(question, todo, graph)
    Map.merge(reply, %{source: :rules, error: Anthropic.describe_error(reason)})
  end

  @doc """
  Applies a pending proposal to the path. If the path changed since the
  proposal was made, the proposal is marked stale instead.
  """
  def apply_proposal(%Profile{} = profile, %Message{proposal_status: :pending} = message) do
    summary = "Reordered after a discussion with the coach: " <> proposal_names(message.proposal)

    case Paths.reorder(profile, message.proposal, summary) do
      {:ok, steps} ->
        {:ok, _} = set_status(message, :applied)
        {:ok, steps}

      {:error, _reason} = error ->
        {:ok, _} = set_status(message, :stale)
        error
    end
  end

  def dismiss_proposal(%Message{proposal_status: :pending} = message),
    do: set_status(message, :dismissed)

  def get_message!(%Profile{id: profile_id}, id),
    do: Repo.get_by!(Message, id: id, profile_id: profile_id)

  def clear_conversation(%Profile{id: profile_id}) do
    Repo.delete_all(from m in Message, where: m.profile_id == ^profile_id)
    :ok
  end

  defp set_status(message, status),
    do: message |> Ecto.Changeset.change(proposal_status: status) |> Repo.update()

  defp proposal_names(ids) do
    graph = Skills.graph()
    Enum.map_join(ids, " → ", &Graph.name(graph, &1))
  end
end
