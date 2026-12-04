defmodule LearningPathWeb.GapLive do
  @moduledoc "Gap analysis: what the goal needs that the profile doesn't cover yet."
  use LearningPathWeb, :live_view

  import LearningPathWeb.ProfileComponents

  alias LearningPath.{Goals, Profiles, Skills}

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    profile = Profiles.get_profile!(id)

    {:ok,
     socket
     |> assign(:page_title, "Gap · #{profile.name}")
     |> assign(:profile, profile)
     |> load()}
  end

  defp load(socket) do
    profile = socket.assigns.profile
    gap = Goals.gap(profile)
    in_goal = MapSet.new(gap.missing ++ gap.covered, & &1.skill.id)

    socket
    |> assign(:gap, gap)
    |> assign(:addable_skills, Enum.reject(Skills.list_skills(), &MapSet.member?(in_goal, &1.id)))
    |> assign(:add_form, to_form(%{"skill_id" => "", "target_level" => "3"}, as: :requirement))
  end

  @impl true
  def handle_event("remove", %{"id" => id}, socket) do
    requirement = Goals.get_requirement!(socket.assigns.profile, id)
    {:ok, _} = Goals.remove_requirement(requirement)
    {:noreply, socket |> sync_path(socket.assigns.profile) |> load()}
  end

  def handle_event("restore", %{"id" => id}, socket) do
    requirement = Goals.get_requirement!(socket.assigns.profile, id)
    {:ok, _} = Goals.restore_requirement(requirement)
    {:noreply, socket |> sync_path(socket.assigns.profile) |> load()}
  end

  def handle_event("add", %{"requirement" => %{"skill_id" => ""}}, socket) do
    {:noreply, put_flash(socket, :error, "Choose a skill to add to the goal.")}
  end

  def handle_event(
        "add",
        %{"requirement" => %{"skill_id" => skill_id, "target_level" => level}},
        socket
      ) do
    {:ok, _} =
      Goals.add_requirement(
        socket.assigns.profile,
        String.to_integer(skill_id),
        String.to_integer(level)
      )

    {:noreply, socket |> sync_path(socket.assigns.profile) |> load()}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.profile_header profile={@profile} active={:gap} />

      <%= if @profile.goal_kind == nil do %>
        <div id="no-goal" class="py-12 text-center">
          <p class="text-base-content/70">Set a goal first, then the gap appears here.</p>
          <.button navigate={~p"/profiles/#{@profile}"} class="btn btn-primary mt-4">Set a goal</.button>
        </div>
      <% else %>
        <div class="grid gap-12 lg:grid-cols-[1fr_20rem]">
          <div class="space-y-10">
            <.section title="To learn">
              <:aside>
                <span class="text-sm text-base-content/60 tabular">{length(@gap.missing)} skills</span>
              </:aside>
              <table id="gap-missing" class="w-full text-left text-sm">
                <thead class="border-b border-base-300 text-xs text-base-content/60">
                  <tr>
                    <th class="py-2 font-medium">Skill</th>
                    <th class="py-2 font-medium">Why</th>
                    <th class="py-2 font-medium">You</th>
                    <th class="py-2 font-medium">Needed</th>
                    <th class="py-2"><span class="sr-only">Actions</span></th>
                  </tr>
                </thead>
                <tbody class="divide-y divide-base-300">
                  <tr :if={@gap.missing == []}>
                    <td colspan="5" class="py-6 text-base-content/60">
                      Nothing missing. Your profile already covers this goal.
                    </td>
                  </tr>
                  <tr :for={item <- @gap.missing} id={"missing-#{item.skill.id}"}>
                    <td class="py-2.5 pr-3 font-medium">{item.skill.name}</td>
                    <td class="py-2.5 pr-3 text-base-content/70">{item.requirement.reason}</td>
                    <td class="py-2.5 pr-3">
                      <span :if={item.current_level == 0} class="text-base-content/50">new</span>
                      <.level :if={item.current_level > 0} level={item.current_level} />
                    </td>
                    <td class="py-2.5 pr-3"><.level level={item.target_level} /></td>
                    <td class="py-2.5 text-right">
                      <button
                        phx-click="remove"
                        phx-value-id={item.requirement.id}
                        class="btn btn-ghost btn-xs"
                        aria-label={"Remove #{item.skill.name} from the goal"}
                      >
                        Remove
                      </button>
                    </td>
                  </tr>
                </tbody>
              </table>
            </.section>

            <.section :if={@gap.covered != []} title="Already covered, skipped">
              <ul id="gap-covered" class="flex flex-wrap gap-2">
                <li
                  :for={item <- @gap.covered}
                  id={"covered-#{item.skill.id}"}
                  class="flex items-center gap-1.5 rounded-full border border-base-300 px-3 py-1 text-sm"
                >
                  <.icon name="hero-check" class="size-4 text-success" />
                  {item.skill.name}
                </li>
              </ul>
            </.section>

            <.section :if={@gap.excluded != []} title="Removed by you">
              <ul id="gap-excluded" class="flex flex-wrap gap-2">
                <li :for={item <- @gap.excluded} id={"excluded-#{item.skill.id}"}>
                  <button
                    phx-click="restore"
                    phx-value-id={item.requirement.id}
                    class="flex items-center gap-1.5 rounded-full border border-dashed border-base-300 px-3 py-1 text-sm text-base-content/60 hover:text-base-content"
                  >
                    <.icon name="hero-arrow-uturn-left" class="size-3.5" />
                    {item.skill.name}
                  </button>
                </li>
              </ul>
            </.section>
          </div>

          <aside class="space-y-6">
            <div class="rounded-box border border-base-300 bg-base-200/60 p-5">
              <h2 class="text-base font-semibold">Add a skill to the goal</h2>
              <p class="mt-1 text-sm text-base-content/70">
                Anything it builds on in the skill graph comes along as a prerequisite.
              </p>
              <.form for={@add_form} id="add-requirement-form" phx-submit="add" class="mt-4">
                <.input
                  field={@add_form[:skill_id]}
                  type="select"
                  label="Skill"
                  prompt="Choose a skill"
                  options={skill_options(@addable_skills)}
                />
                <.input
                  field={@add_form[:target_level]}
                  type="select"
                  label="Needed level"
                  options={level_options()}
                />
                <.button class="btn btn-primary btn-soft w-full">Add to goal</.button>
              </.form>
            </div>

            <.button
              navigate={~p"/profiles/#{@profile}/path"}
              variant="primary"
              class="btn btn-primary w-full"
              id="to-path"
            >
              See the learning path <.icon name="hero-arrow-right" class="size-4" />
            </.button>
          </aside>
        </div>
      <% end %>
    </Layouts.app>
    """
  end
end
