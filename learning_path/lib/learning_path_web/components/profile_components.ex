defmodule LearningPathWeb.ProfileComponents do
  @moduledoc "Pieces shared by the profile, gap and path screens."
  use LearningPathWeb, :html

  alias LearningPath.{Goals, Paths}
  alias LearningPath.Profiles.ProfileSkill

  attr :profile, :map, required: true
  attr :active, :atom, required: true, values: [:profile, :gap, :path]

  def profile_header(assigns) do
    ~H"""
    <div class="mb-8 flex flex-wrap items-end justify-between gap-4 border-b border-base-300">
      <div class="pb-4">
        <h1 class="text-2xl font-semibold tracking-tight text-balance">{@profile.name}</h1>
        <p class="mt-1 text-sm text-base-content/70">
          {@profile.years_experience} years of experience ·
          <%= if title = Goals.goal_title(@profile) do %>
            <span class="text-base-content">{title}</span>
          <% else %>
            no goal yet
          <% end %>
        </p>
      </div>
      <nav class="-mb-px flex gap-1" aria-label="Profile sections">
        <.tab navigate={~p"/profiles/#{@profile}"} active={@active == :profile} id="tab-profile">
          Skills &amp; goal
        </.tab>
        <.tab navigate={~p"/profiles/#{@profile}/gap"} active={@active == :gap} id="tab-gap">
          Gap
        </.tab>
        <.tab navigate={~p"/profiles/#{@profile}/path"} active={@active == :path} id="tab-path">
          Path &amp; coach
        </.tab>
      </nav>
    </div>
    """
  end

  attr :navigate, :string, required: true
  attr :active, :boolean, default: false
  attr :id, :string, required: true
  slot :inner_block, required: true

  defp tab(assigns) do
    ~H"""
    <.link
      id={@id}
      navigate={@navigate}
      aria-current={@active && "page"}
      class={[
        "border-b-2 px-3 py-2 text-sm font-medium transition-colors",
        @active && "border-primary text-base-content",
        !@active && "border-transparent text-base-content/60 hover:text-base-content"
      ]}
    >
      {render_slot(@inner_block)}
    </.link>
    """
  end

  attr :level, :integer, required: true

  def level(assigns) do
    ~H"""
    <span class="tabular whitespace-nowrap text-sm" title={ProfileSkill.level_label(@level)}>
      <span class="sr-only">Level {@level}: </span>
      <span
        :for={n <- 1..5}
        aria-hidden="true"
        class={[
          "inline-block size-1.5 rounded-full mr-0.5 align-middle",
          n <= @level && "bg-primary",
          n > @level && "bg-base-300"
        ]}
      />
      <span class="ml-1 text-base-content/70">{ProfileSkill.level_label(@level)}</span>
    </span>
    """
  end

  attr :title, :string, required: true
  attr :class, :any, default: nil
  slot :inner_block, required: true
  slot :aside

  def section(assigns) do
    ~H"""
    <section class={@class}>
      <div class="mb-3 flex items-baseline justify-between gap-4">
        <h2 class="text-base font-semibold">{@title}</h2>
        {render_slot(@aside)}
      </div>
      {render_slot(@inner_block)}
    </section>
    """
  end

  def level_options,
    do: Enum.map(ProfileSkill.levels(), &{"#{&1} · #{ProfileSkill.level_label(&1)}", &1})

  def skill_options(skills), do: Enum.map(skills, &{&1.name, &1.id})

  @doc "Runs a path sync after a change and flashes what happened to the path, if anything."
  def sync_path(socket, profile) do
    {:ok, changes} = Paths.sync(profile)

    case Paths.describe_changes(changes) do
      nil -> socket
      description -> Phoenix.LiveView.put_flash(socket, :info, "Path updated. " <> description)
    end
  end
end
