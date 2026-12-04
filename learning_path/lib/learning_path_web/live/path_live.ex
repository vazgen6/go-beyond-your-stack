defmodule LearningPathWeb.PathLive do
  @moduledoc """
  The learning path, progress through it, and the coach that argues about its order.
  """
  use LearningPathWeb, :live_view

  import LearningPathWeb.ProfileComponents

  alias LearningPath.{Coach, Paths, Profiles, Skills}
  alias LearningPath.Paths.{Planner, Step}
  alias LearningPath.Skills.Graph

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    profile = Profiles.get_profile!(id)
    {:ok, _changes} = Paths.sync(profile)

    {:ok,
     socket
     |> assign(:page_title, "Path · #{profile.name}")
     |> assign(:profile, profile)
     |> assign(:offline, false)
     |> assign(:thinking, false)
     |> assign(:llm_configured, Coach.llm_configured?())
     |> assign(:coach_form, to_form(Coach.change_user_message(), as: :message))
     |> stream(:messages, Coach.list_messages(profile))
     |> load_path()}
  end

  defp load_path(socket) do
    profile = socket.assigns.profile
    steps = Paths.list_steps(profile)
    graph = Skills.graph()
    todo = Enum.reject(steps, &Step.done?/1)
    todo_ids = MapSet.new(todo, & &1.skill_id)

    builds_on =
      Map.new(todo, fn step ->
        names =
          for id <- Graph.ancestors(graph, step.skill_id),
              MapSet.member?(todo_ids, id),
              do: Graph.name(graph, id)

        {step.id, names}
      end)

    socket
    |> assign(:steps, steps)
    |> assign(:next_step, Paths.next_step(steps))
    |> assign(:progress, Paths.progress(steps))
    |> assign(:builds_on, builds_on)
    |> assign(:todo_order, Enum.map(todo, & &1.skill_id))
    |> assign(:skill_names, Map.new(Graph.skills(graph), &{&1.id, &1.name}))
    |> assign(:events, Paths.list_events(profile))
    |> assign(:suggestions, suggestions(todo))
  end

  defp suggestions([]), do: []

  defp suggestions([first | _] = todo) do
    last = List.last(todo)

    Enum.uniq([
      "#{last.skill.name} first, I need it at work",
      "Why is #{first.skill.name} first?",
      "Push #{first.skill.name} later"
    ])
  end

  # Progress

  @impl true
  def handle_event("toggle_checkpoint", %{"step" => step_id, "index" => index}, socket) do
    step = Paths.get_step!(socket.assigns.profile, step_id)

    {:ok, step, transition} =
      Paths.toggle_checkpoint(socket.assigns.profile, step, String.to_integer(index))

    {:noreply, after_transition(socket, step, transition)}
  end

  def handle_event("complete_step", %{"step" => step_id}, socket) do
    step = Paths.get_step!(socket.assigns.profile, step_id)
    {:ok, step, transition} = Paths.complete_step(socket.assigns.profile, step)
    {:noreply, after_transition(socket, step, transition)}
  end

  # Coach

  def handle_event("toggle_offline", _params, socket) do
    {:noreply, update(socket, :offline, &(not &1))}
  end

  def handle_event("send", %{"message" => %{"content" => content}}, socket) do
    {:noreply, ask_coach(socket, content)}
  end

  def handle_event("suggest", %{"text" => text}, socket) do
    {:noreply, ask_coach(socket, text)}
  end

  def handle_event("apply_proposal", %{"id" => id}, socket) do
    profile = socket.assigns.profile
    message = Coach.get_message!(profile, id)

    socket =
      case Coach.apply_proposal(profile, message) do
        {:ok, _steps} ->
          put_flash(socket, :info, "Path reordered. Your completed steps are untouched.")

        {:error, _reason} ->
          put_flash(socket, :error, "The path changed since that proposal. Ask the coach again.")
      end

    {:noreply,
     socket
     |> stream_insert(:messages, Coach.get_message!(profile, id))
     |> load_path()}
  end

  def handle_event("dismiss_proposal", %{"id" => id}, socket) do
    {:ok, message} = Coach.dismiss_proposal(Coach.get_message!(socket.assigns.profile, id))
    {:noreply, stream_insert(socket, :messages, message)}
  end

  def handle_event("clear_chat", _params, socket) do
    :ok = Coach.clear_conversation(socket.assigns.profile)
    {:noreply, stream(socket, :messages, [], reset: true)}
  end

  @impl true
  def handle_async(:coach_reply, {:ok, {:ok, message}}, socket) do
    {:noreply, socket |> assign(:thinking, false) |> stream_insert(:messages, message)}
  end

  def handle_async(:coach_reply, {:exit, reason}, socket) do
    {:ok, message} = Coach.reply(socket.assigns.profile, offline: {:exit, reason})

    {:noreply,
     socket
     |> assign(:thinking, false)
     |> put_flash(:error, "The coach crashed; the rules answered instead.")
     |> stream_insert(:messages, message)}
  end

  defp ask_coach(%{assigns: %{thinking: true}} = socket, _content), do: socket

  defp ask_coach(socket, content) do
    profile = socket.assigns.profile

    case Coach.post_user_message(profile, %{content: content}) do
      {:ok, message} ->
        profile = Profiles.get_profile!(profile.id)
        opts = [offline: socket.assigns.offline]

        socket
        |> assign(:thinking, true)
        |> assign(:coach_form, to_form(Coach.change_user_message(), as: :message))
        |> stream_insert(:messages, message)
        |> start_async(:coach_reply, fn -> Coach.reply(profile, opts) end)

      {:error, changeset} ->
        assign(socket, :coach_form, to_form(changeset, as: :message))
    end
  end

  defp after_transition(socket, step, :completed) do
    socket = load_path(socket)

    message =
      case socket.assigns.next_step do
        nil -> "#{step.skill.name} done. That was the last step: the goal is covered."
        next -> "#{step.skill.name} done. Next up: #{next.skill.name}."
      end

    put_flash(socket, :info, message)
  end

  defp after_transition(socket, step, :reopened) do
    socket
    |> load_path()
    |> put_flash(:info, "Reopened #{step.skill.name}. Your level for it is back to where it was.")
  end

  defp after_transition(socket, _step, :progress), do: load_path(socket)

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.profile_header profile={@profile} active={:path} />

      <%= if @steps == [] do %>
        <div id="empty-path" class="py-12 text-center">
          <p class="text-base-content/70">
            <%= if @profile.goal_kind do %>
              Nothing to learn: your profile already covers this goal.
            <% else %>
              Set a goal and the path is planned from the gap.
            <% end %>
          </p>
          <.button navigate={~p"/profiles/#{@profile}"} class="btn btn-primary mt-4">
            Edit skills &amp; goal
          </.button>
        </div>
      <% else %>
        <div class="grid gap-10 lg:grid-cols-[1fr_24rem]">
          <div>
            <div id="progress" class="mb-6">
              <div class="flex items-baseline justify-between gap-4 text-sm">
                <p>
                  <span class="font-semibold tabular">{@progress.done} of {@progress.total}</span>
                  steps done
                </p>
                <p :if={@next_step} class="text-base-content/70">
                  Next: <span class="font-medium text-base-content">{@next_step.skill.name}</span>
                </p>
              </div>
              <div
                class="mt-2 h-1.5 overflow-hidden rounded-full bg-base-300"
                role="progressbar"
                aria-valuenow={@progress.percent}
                aria-valuemin="0"
                aria-valuemax="100"
                aria-label="Path progress"
              >
                <div
                  class="h-full rounded-full bg-primary transition-[width] duration-500"
                  style={"width: #{@progress.percent}%"}
                />
              </div>
            </div>

            <ol id="steps" class="space-y-2">
              <.step_item
                :for={{step, n} <- Enum.with_index(@steps, 1)}
                step={step}
                number={n}
                next?={@next_step && @next_step.id == step.id}
                builds_on={Map.get(@builds_on, step.id, [])}
              />
            </ol>

            <.section title="Path history" class="mt-10">
              <ul id="events" class="space-y-2 text-sm">
                <li :for={event <- @events} id={"event-#{event.id}"} class="flex gap-3">
                  <.icon
                    name={event_icon(event.kind)}
                    class="mt-0.5 size-4 shrink-0 text-base-content/50"
                  />
                  <span class="flex-1">{event.summary}</span>
                  <time
                    class="shrink-0 text-base-content/50 tabular"
                    datetime={DateTime.to_iso8601(event.inserted_at)}
                  >
                    {Calendar.strftime(event.inserted_at, "%d %b %H:%M")}
                  </time>
                </li>
              </ul>
            </.section>
          </div>

          <aside class="lg:sticky lg:top-6 lg:self-start">
            <.coach_panel
              streams={@streams}
              form={@coach_form}
              thinking={@thinking}
              offline={@offline}
              llm_configured={@llm_configured}
              todo_order={@todo_order}
              skill_names={@skill_names}
              suggestions={@suggestions}
            />
          </aside>
        </div>
      <% end %>
    </Layouts.app>
    """
  end

  attr :step, Step, required: true
  attr :number, :integer, required: true
  attr :next?, :boolean, default: false
  attr :builds_on, :list, default: []

  defp step_item(assigns) do
    {done, total} = Step.progress(assigns.step)
    assigns = assign(assigns, done_count: done, total: total, done?: Step.done?(assigns.step))

    ~H"""
    <li
      id={"step-#{@step.id}"}
      class={[
        "rounded-box border transition-colors",
        @next? &&
          "border-primary bg-base-100 shadow-[0_2px_10px_-4px_color-mix(in_oklch,var(--color-primary)_45%,transparent)]",
        !@next? && "border-base-300",
        @done? && "bg-base-200/50"
      ]}
    >
      <%!-- Keyed on next? so the step that becomes next re-mounts open; otherwise the user's open/closed choice survives patches --%>
      <details
        id={"step-details-#{@step.id}-#{@next?}"}
        open={@next?}
        phx-mounted={JS.ignore_attributes(["open"])}
        class="group"
      >
        <summary class="flex cursor-pointer list-none items-center gap-3 px-4 py-3">
          <span class={[
            "flex size-7 shrink-0 items-center justify-center rounded-full text-xs font-semibold tabular",
            @done? && "bg-success/15 text-success",
            @next? && "bg-primary text-primary-content",
            !@done? && !@next? && "bg-base-300 text-base-content/70"
          ]}>
            <%= if @done? do %>
              <.icon name="hero-check-micro" class="size-4" />
            <% else %>
              {@number}
            <% end %>
          </span>
          <div class="min-w-0 flex-1">
            <p class={["font-medium", @done? && "text-base-content/60"]}>
              {@step.skill.name}
              <span
                :if={@next?}
                class="ml-2 rounded-full bg-primary/10 px-2 py-0.5 text-xs font-medium text-primary"
              >
                Up next
              </span>
            </p>
            <p class="text-xs text-base-content/60">
              <span class="tabular">Level {@step.from_level} → {@step.target_level}</span>
              <span :if={@builds_on != []}> · builds on {Enum.join(@builds_on, ", ")}</span>
            </p>
          </div>
          <span class="text-xs text-base-content/60 tabular">{@done_count}/{@total}</span>
          <.icon
            name="hero-chevron-down-micro"
            class="size-4 text-base-content/40 transition-transform group-open:rotate-180"
          />
        </summary>

        <div class="border-t border-base-300 px-4 py-3">
          <ul class="space-y-2">
            <li :for={{checkpoint, index} <- Enum.with_index(@step.checkpoints)}>
              <label class="flex cursor-pointer items-start gap-3 text-sm">
                <input
                  type="checkbox"
                  id={"checkpoint-#{@step.id}-#{index}"}
                  class="checkbox checkbox-sm checkbox-primary mt-0.5"
                  checked={checkpoint.done}
                  phx-click="toggle_checkpoint"
                  phx-value-step={@step.id}
                  phx-value-index={index}
                />
                <span class={checkpoint.done && "text-base-content/50 line-through"}>{checkpoint.title}</span>
              </label>
            </li>
          </ul>
          <div :if={not @done?} class="mt-3 flex justify-end">
            <button
              id={"complete-#{@step.id}"}
              phx-click="complete_step"
              phx-value-step={@step.id}
              class="btn btn-ghost btn-xs"
            >
              I already know this
            </button>
          </div>
        </div>
      </details>
    </li>
    """
  end

  attr :streams, :map, required: true
  attr :form, :map, required: true
  attr :thinking, :boolean, required: true
  attr :offline, :boolean, required: true
  attr :llm_configured, :boolean, required: true
  attr :todo_order, :list, required: true
  attr :skill_names, :map, required: true
  attr :suggestions, :list, required: true

  defp coach_panel(assigns) do
    ~H"""
    <div
      id="coach"
      class="flex max-h-[calc(100vh-3rem)] flex-col rounded-box border border-base-300 bg-base-200/60"
    >
      <div class="flex items-start justify-between gap-3 border-b border-base-300 px-4 py-3">
        <div>
          <h2 class="text-base font-semibold">Coach</h2>
          <p class="text-xs text-base-content/70">
            Argue with it about the order. The skill graph has the final word.
          </p>
        </div>
        <button phx-click="clear_chat" class="btn btn-ghost btn-xs" id="clear-chat">Clear</button>
      </div>

      <div class="flex items-center justify-between gap-3 border-b border-base-300 px-4 py-2 text-xs">
        <span id="coach-mode" class="flex items-center gap-1.5">
          <span class={[
            "size-2 rounded-full",
            @llm_configured && !@offline && "bg-success",
            (!@llm_configured || @offline) && "bg-warning"
          ]} />
          <%= cond do %>
            <% @offline -> %>
              LLM outage simulated, rules only
            <% @llm_configured -> %>
              Claude, checked by the rules
            <% true -> %>
              No API key, rules only
          <% end %>
        </span>
        <label
          :if={@llm_configured}
          class="flex cursor-pointer items-center gap-1.5 text-base-content/70"
        >
          <input
            type="checkbox"
            id="offline-toggle"
            class="toggle toggle-xs"
            checked={@offline}
            phx-click="toggle_offline"
          /> Simulate outage
        </label>
      </div>

      <div id="messages" phx-update="stream" class="flex-1 space-y-3 overflow-y-auto px-4 py-4">
        <p id="messages-empty" class="hidden only:block text-sm text-base-content/60">
          Disagree with the order? Say so, e.g. "Docker before TypeScript", "Kubernetes first",
          or ask why a step is where it is.
        </p>
        <.coach_message
          :for={{dom_id, message} <- @streams.messages}
          id={dom_id}
          message={message}
          todo_order={@todo_order}
          skill_names={@skill_names}
        />
      </div>

      <div
        :if={@thinking}
        id="coach-thinking"
        class="flex items-center gap-2 px-4 pb-2 text-xs text-base-content/60"
      >
        <.icon name="hero-arrow-path" class="size-3.5 motion-safe:animate-spin" /> Coach is thinking…
      </div>

      <div class="border-t border-base-300 px-4 py-3">
        <div :if={@suggestions != []} class="mb-2 flex flex-wrap gap-1.5">
          <button
            :for={text <- @suggestions}
            phx-click="suggest"
            phx-value-text={text}
            disabled={@thinking}
            class="rounded-full border border-base-300 bg-base-100 px-2.5 py-1 text-xs text-base-content/80 hover:border-primary hover:text-base-content disabled:opacity-50"
          >
            {text}
          </button>
        </div>
        <.form for={@form} id="coach-form" phx-submit="send" class="flex items-start gap-2">
          <div class="flex-1">
            <.input field={@form[:content]} placeholder="I'd rather start with…" autocomplete="off" />
          </div>
          <button class="btn btn-primary mt-1" disabled={@thinking} aria-label="Send">
            <.icon name="hero-paper-airplane-micro" class="size-4" />
          </button>
        </.form>
      </div>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :message, :map, required: true
  attr :todo_order, :list, required: true
  attr :skill_names, :map, required: true

  defp coach_message(%{message: %{role: :user}} = assigns) do
    ~H"""
    <div id={@id} class="flex justify-end">
      <p class="max-w-[85%] rounded-box bg-primary px-3 py-2 text-sm text-primary-content">
        {@message.content}
      </p>
    </div>
    """
  end

  defp coach_message(assigns) do
    assigns =
      assign(assigns, :moved, Planner.moved(assigns.todo_order, assigns.message.proposal || []))

    ~H"""
    <div id={@id} class="coach-reply max-w-[95%] space-y-2">
      <div class="rounded-box border border-base-300 bg-base-100 px-3 py-2 text-sm">
        <p class="mb-1 flex items-center gap-2 text-xs">
          <span class={["rounded-full px-2 py-0.5 font-medium", verdict_class(@message.verdict)]}>
            {verdict_label(@message.verdict)}
          </span>
          <span class="text-base-content/60">
            <%= if @message.source == :llm do %>
              via Claude
            <% else %>
              via rules<span :if={@message.error}> · {@message.error}</span>
            <% end %>
          </span>
        </p>
        <p class="whitespace-pre-line">{@message.content}</p>
      </div>

      <div
        :if={@message.proposal}
        id={"proposal-#{@message.id}"}
        class="rounded-box border border-dashed border-base-300 px-3 py-2 text-sm"
      >
        <p class="mb-1 text-xs font-medium text-base-content/70">Proposed order</p>
        <ol class="mb-2 space-y-0.5">
          <li
            :for={{skill_id, index} <- Enum.with_index(@message.proposal)}
            class="flex items-baseline gap-2"
          >
            <span class="w-4 text-right text-base-content/50 tabular">{index + 1}</span>
            <%= if @message.proposal_status == :pending and MapSet.member?(@moved, skill_id) do %>
              <span class="rounded bg-accent/25 px-1 font-medium">
                {Map.get(@skill_names, skill_id, "?")}
              </span>
              <span
                :if={position(@todo_order, skill_id)}
                class="text-xs text-base-content/60 tabular"
              >
                was {position(@todo_order, skill_id)}
              </span>
            <% else %>
              <span>{Map.get(@skill_names, skill_id, "?")}</span>
            <% end %>
          </li>
        </ol>
        <%= case @message.proposal_status do %>
          <% :pending -> %>
            <div class="flex gap-2">
              <button
                phx-click="apply_proposal"
                phx-value-id={@message.id}
                class="btn btn-primary btn-xs"
                id={"apply-#{@message.id}"}
              >
                Apply this order
              </button>
              <button
                phx-click="dismiss_proposal"
                phx-value-id={@message.id}
                class="btn btn-ghost btn-xs"
              >
                Keep mine
              </button>
            </div>
          <% :applied -> %>
            <p class="text-xs text-success">Applied to your path.</p>
          <% :dismissed -> %>
            <p class="text-xs text-base-content/60">Dismissed.</p>
          <% :stale -> %>
            <p class="text-xs text-warning">The path changed since this proposal.</p>
        <% end %>
      </div>
    </div>
    """
  end

  defp position(order, skill_id) do
    case Enum.find_index(order, &(&1 == skill_id)) do
      nil -> nil
      index -> index + 1
    end
  end

  defp verdict_label(:agree), do: "Agrees"
  defp verdict_label(:disagree), do: "Pushes back"
  defp verdict_label(:compromise), do: "Compromise"
  defp verdict_label(:explain), do: "Explains"

  defp verdict_class(:agree), do: "bg-success/15 text-success"
  defp verdict_class(:disagree), do: "bg-error/10 text-error"
  defp verdict_class(:compromise), do: "bg-accent/25 text-accent-content"
  defp verdict_class(:explain), do: "bg-base-300 text-base-content/80"

  defp event_icon(:planned), do: "hero-map"
  defp event_icon(:replanned), do: "hero-arrow-path"
  defp event_icon(:reordered), do: "hero-arrows-up-down"
  defp event_icon(:completed), do: "hero-check-circle"
  defp event_icon(:reopened), do: "hero-arrow-uturn-left"
end
