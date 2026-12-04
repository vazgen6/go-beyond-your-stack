defmodule LearningPathWeb.ProfileLive.Show do
  @moduledoc "Skill profile and goal."
  use LearningPathWeb, :live_view

  import LearningPathWeb.ProfileComponents

  alias LearningPath.{Goals, Profiles, Skills}
  alias LearningPath.Goals.Roles

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    profile = Profiles.get_profile!(id)

    {:ok,
     socket
     |> assign(:page_title, profile.name)
     |> assign(:custom_skill_form, to_form(Skills.change_skill(), as: :custom_skill))
     |> assign(:goal_form, to_form(Goals.change_goal(profile)))
     |> load(profile)}
  end

  defp load(socket, profile) do
    skills = Skills.list_skills()
    owned = MapSet.new(profile.skills, & &1.skill_id)

    socket
    |> assign(:profile, profile)
    |> assign(:profile_form, to_form(Profiles.change_profile(profile)))
    |> assign(:skill_form, new_skill_form())
    |> assign(:all_skills, skills)
    |> assign(:addable_skills, Enum.reject(skills, &MapSet.member?(owned, &1.id)))
    |> assign(:owned_skills, Enum.sort_by(profile.skills, &{-&1.level, &1.skill.name}))
  end

  defp new_skill_form,
    do: to_form(%{"skill_id" => "", "level" => "3", "years" => "1"}, as: :skill)

  defp reload(socket), do: load(socket, Profiles.get_profile!(socket.assigns.profile.id))

  @impl true
  def handle_event("save_profile", %{"profile" => params}, socket) do
    case Profiles.update_profile(socket.assigns.profile, params) do
      {:ok, _profile} -> {:noreply, socket |> put_flash(:info, "Profile saved.") |> reload()}
      {:error, changeset} -> {:noreply, assign(socket, :profile_form, to_form(changeset))}
    end
  end

  def handle_event("add_skill", %{"skill" => params}, socket) do
    case Profiles.put_skill(socket.assigns.profile, params) do
      {:ok, _} ->
        {:noreply, socket |> sync_path(socket.assigns.profile) |> reload()}

      {:error, changeset} ->
        {:noreply, assign(socket, :skill_form, to_form(changeset, as: :skill))}
    end
  end

  def handle_event("update_skill", %{"row" => params}, socket) do
    {:ok, _} = Profiles.put_skill(socket.assigns.profile, params)
    {:noreply, socket |> sync_path(socket.assigns.profile) |> reload()}
  end

  def handle_event("remove_skill", %{"skill-id" => skill_id}, socket) do
    :ok = Profiles.remove_skill(socket.assigns.profile, String.to_integer(skill_id))
    {:noreply, socket |> sync_path(socket.assigns.profile) |> reload()}
  end

  def handle_event("add_custom_skill", %{"custom_skill" => params}, socket) do
    case Skills.create_custom_skill(params) do
      {:ok, skill} ->
        {:noreply,
         socket
         |> put_flash(:info, "#{skill.name} added to the skill graph.")
         |> assign(:custom_skill_form, to_form(Skills.change_skill(), as: :custom_skill))
         |> reload()}

      {:error, changeset} ->
        {:noreply, assign(socket, :custom_skill_form, to_form(changeset, as: :custom_skill))}
    end
  end

  def handle_event("validate_goal", %{"profile" => params}, socket) do
    changeset = Goals.change_goal(socket.assigns.profile, params)
    {:noreply, assign(socket, :goal_form, to_form(changeset, action: :validate))}
  end

  def handle_event("save_goal", %{"profile" => params}, socket) do
    case Goals.set_goal(socket.assigns.profile, params) do
      {:ok, profile} ->
        {:noreply,
         socket
         |> sync_path(profile)
         |> assign(:goal_form, to_form(Goals.change_goal(profile)))
         |> push_navigate(to: ~p"/profiles/#{profile}/gap")}

      {:error, changeset} ->
        {:noreply, assign(socket, :goal_form, to_form(changeset, action: :validate))}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.profile_header profile={@profile} active={:profile} />

      <div class="grid gap-12 lg:grid-cols-[1fr_22rem]">
        <div class="space-y-10">
          <.section title="Skills you already have">
            <:aside>
              <span class="text-sm text-base-content/60 tabular">{length(@owned_skills)} skills</span>
            </:aside>

            <ul id="owned-skills" class="divide-y divide-base-300 border-y border-base-300">
              <li :if={@owned_skills == []} class="py-5 text-sm text-base-content/60">
                Nothing yet. Add what you know so the gap skips it.
              </li>
              <li :for={ps <- @owned_skills} id={"owned-skill-#{ps.skill_id}"} class="py-2">
                <.form
                  for={to_form(%{}, as: :row)}
                  id={"skill-row-#{ps.skill_id}"}
                  phx-change="update_skill"
                  class="flex flex-wrap items-center gap-3"
                >
                  <input type="hidden" name="row[skill_id]" value={ps.skill_id} />
                  <span class="min-w-40 flex-1 font-medium">{ps.skill.name}</span>
                  <label class="sr-only" for={"level-#{ps.skill_id}"}>Level for {ps.skill.name}</label>
                  <select id={"level-#{ps.skill_id}"} name="row[level]" class="select select-sm w-44">
                    {Phoenix.HTML.Form.options_for_select(level_options(), ps.level)}
                  </select>
                  <label class="flex items-center gap-1 text-sm text-base-content/70">
                    <input
                      type="number"
                      name="row[years]"
                      value={ps.years}
                      min="0"
                      max="59"
                      class="input input-sm w-16 tabular"
                      phx-debounce="400"
                    /> yrs
                  </label>
                  <button
                    type="button"
                    phx-click="remove_skill"
                    phx-value-skill-id={ps.skill_id}
                    class="btn btn-ghost btn-sm btn-square"
                    aria-label={"Remove #{ps.skill.name}"}
                  >
                    <.icon name="hero-x-mark" class="size-4" />
                  </button>
                </.form>
              </li>
            </ul>

            <.form
              for={@skill_form}
              id="add-skill-form"
              phx-submit="add_skill"
              class="mt-4 flex flex-wrap items-end gap-3"
            >
              <div class="min-w-48 flex-1">
                <.input
                  field={@skill_form[:skill_id]}
                  type="select"
                  label="Add a skill"
                  prompt="Choose a skill"
                  options={skill_options(@addable_skills)}
                />
              </div>
              <div class="w-44">
                <.input
                  field={@skill_form[:level]}
                  type="select"
                  label="Level"
                  options={level_options()}
                />
              </div>
              <div class="w-20">
                <.input field={@skill_form[:years]} type="number" label="Years" min="0" />
              </div>
              <div class="mb-2">
                <.button class="btn btn-primary btn-soft" phx-disable-with="Adding…">Add</.button>
              </div>
            </.form>
          </.section>

          <.section title="Missing from the skill graph?">
            <p class="mb-3 text-sm text-base-content/70">
              Add a custom skill. Give it a parent if it builds on one, so paths learn the parent first.
            </p>
            <.form
              for={@custom_skill_form}
              id="custom-skill-form"
              phx-submit="add_custom_skill"
              class="flex flex-wrap items-end gap-3"
            >
              <div class="min-w-48 flex-1">
                <.input
                  field={@custom_skill_form[:name]}
                  label="Skill name"
                  placeholder="e.g. Phoenix LiveView"
                />
              </div>
              <div class="min-w-48 flex-1">
                <.input
                  field={@custom_skill_form[:parent_id]}
                  type="select"
                  label="Builds on"
                  prompt="Nothing"
                  options={skill_options(@all_skills)}
                />
              </div>
              <div class="mb-2">
                <.button class="btn btn-ghost border-base-300" phx-disable-with="Adding…">Add to graph</.button>
              </div>
            </.form>
          </.section>

          <.section title="About">
            <.form
              for={@profile_form}
              id="about-form"
              phx-submit="save_profile"
              class="flex flex-wrap items-end gap-3"
            >
              <div class="min-w-48 flex-1"><.input field={@profile_form[:name]} label="Name" /></div>
              <div class="w-40">
                <.input
                  field={@profile_form[:years_experience]}
                  type="number"
                  label="Years of experience"
                  min="0"
                />
              </div>
              <div class="mb-2"><.button class="btn btn-ghost border-base-300">Save</.button></div>
            </.form>
          </.section>
        </div>

        <aside>
          <div class="rounded-box border border-base-300 bg-base-200/60 p-5 lg:sticky lg:top-6">
            <h2 class="text-base font-semibold">Goal</h2>
            <p class="mt-1 text-sm text-base-content/70">
              A role, a project you want to build, or a new stack to pick up.
            </p>

            <.form
              for={@goal_form}
              id="goal-form"
              phx-change="validate_goal"
              phx-submit="save_goal"
              class="mt-4"
            >
              <fieldset class="mb-4 grid grid-cols-3 gap-1 rounded-field bg-base-300/60 p-1">
                <legend class="sr-only">Kind of goal</legend>
                <label
                  :for={{kind, label} <- [role: "Role", project: "Project", stack: "Stack"]}
                  class={[
                    "cursor-pointer rounded-field px-2 py-1.5 text-center text-sm transition-colors",
                    to_string(@goal_form[:goal_kind].value) == to_string(kind) &&
                      "bg-base-100 font-medium shadow-sm",
                    to_string(@goal_form[:goal_kind].value) != to_string(kind) &&
                      "text-base-content/70 hover:text-base-content"
                  ]}
                >
                  <input
                    type="radio"
                    name={@goal_form[:goal_kind].name}
                    value={kind}
                    checked={to_string(@goal_form[:goal_kind].value) == to_string(kind)}
                    class="sr-only"
                  />
                  {label}
                </label>
              </fieldset>

              <%= case to_string(@goal_form[:goal_kind].value) do %>
                <% "role" -> %>
                  <.input
                    field={@goal_form[:goal_role]}
                    type="select"
                    label="Role"
                    prompt="Choose a role"
                    options={Roles.options()}
                  />
                <% "stack" -> %>
                  <.input
                    field={@goal_form[:goal_skill_id]}
                    type="select"
                    label="Stack to learn"
                    prompt="Choose a skill"
                    options={skill_options(@all_skills)}
                  />
                <% "project" -> %>
                  <.input
                    field={@goal_form[:goal_description]}
                    type="textarea"
                    label="Describe the project"
                    placeholder="e.g. A Next.js storefront with a PostgreSQL backend, deployed with Docker on AWS"
                    rows="4"
                  />
                  <p class="-mt-1 mb-3 text-xs text-base-content/60">
                    Skills named in the description become the goal.
                  </p>
                <% _ -> %>
                  <p class="mb-3 text-sm text-base-content/60">Pick a kind of goal to continue.</p>
              <% end %>

              <.button variant="primary" class="btn btn-primary w-full" phx-disable-with="Planning…">
                Save goal and see the gap
              </.button>
            </.form>
          </div>
        </aside>
      </div>
    </Layouts.app>
    """
  end
end
