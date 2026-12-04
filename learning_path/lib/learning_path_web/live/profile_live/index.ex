defmodule LearningPathWeb.ProfileLive.Index do
  use LearningPathWeb, :live_view

  alias LearningPath.{Goals, Paths, Profiles}
  alias LearningPath.Profiles.Profile

  @impl true
  def mount(_params, _session, socket) do
    profiles = Profiles.list_profiles()

    {:ok,
     socket
     |> assign(:page_title, "Developers")
     |> assign(:form, to_form(Profiles.change_profile(%Profile{})))
     |> stream(:profiles, Enum.map(profiles, &with_progress/1))}
  end

  defp with_progress(profile) do
    %{id: profile.id, profile: profile, progress: Paths.progress(Paths.list_steps(profile))}
  end

  @impl true
  def handle_event("validate", %{"profile" => params}, socket) do
    changeset = Profiles.change_profile(%Profile{}, params)
    {:noreply, assign(socket, :form, to_form(changeset, action: :validate))}
  end

  def handle_event("create", %{"profile" => params}, socket) do
    case Profiles.create_profile(params) do
      {:ok, profile} ->
        {:noreply,
         socket
         |> put_flash(:info, "Profile created. Add the skills you already have, then set a goal.")
         |> push_navigate(to: ~p"/profiles/#{profile}")}

      {:error, changeset} ->
        {:noreply, assign(socket, :form, to_form(changeset))}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="grid gap-12 lg:grid-cols-[1fr_20rem]">
        <div>
          <h1 class="text-3xl font-semibold tracking-tight text-balance">
            From the skills you have to the role you want
          </h1>
          <p class="mt-3 max-w-[60ch] text-base-content/70">
            Tell it what you know and where you're heading. It works out the gap from the
            skill graph, plans the steps in a sensible order, and a coach will argue with you
            about that order if you disagree.
          </p>

          <h2 class="mt-10 mb-3 text-base font-semibold">Developers</h2>
          <ul
            id="profiles"
            phx-update="stream"
            class="divide-y divide-base-300 border-y border-base-300"
          >
            <li id="profiles-empty" class="hidden only:block py-6 text-sm text-base-content/60">
              No profiles yet. Create one to start a path.
            </li>
            <li :for={{dom_id, row} <- @streams.profiles} id={dom_id}>
              <.link
                navigate={~p"/profiles/#{row.profile}/path"}
                class="group flex items-center justify-between gap-4 py-4"
              >
                <div>
                  <p class="font-medium group-hover:text-primary">{row.profile.name}</p>
                  <p class="text-sm text-base-content/70">
                    {Goals.goal_title(row.profile) || "No goal yet"}
                  </p>
                </div>
                <div class="flex items-center gap-3 text-sm text-base-content/70">
                  <span :if={row.progress.total > 0} class="tabular">
                    {row.progress.done}/{row.progress.total} steps
                  </span>
                  <.icon name="hero-chevron-right" class="size-4" />
                </div>
              </.link>
            </li>
          </ul>
        </div>

        <aside class="lg:pt-2">
          <div class="rounded-box border border-base-300 bg-base-200/60 p-5">
            <h2 class="text-base font-semibold">New developer profile</h2>
            <.form
              for={@form}
              id="profile-form"
              phx-change="validate"
              phx-submit="create"
              class="mt-3"
            >
              <.input field={@form[:name]} label="Name" placeholder="e.g. Ada" autocomplete="off" />
              <.input
                field={@form[:years_experience]}
                type="number"
                label="Years of experience"
                min="0"
              />
              <.button variant="primary" class="btn btn-primary w-full" phx-disable-with="Creating…">
                Create profile
              </.button>
            </.form>
          </div>
        </aside>
      </div>
    </Layouts.app>
    """
  end
end
