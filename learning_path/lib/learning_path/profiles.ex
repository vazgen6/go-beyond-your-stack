defmodule LearningPath.Profiles do
  @moduledoc """
  Developer profiles and the skills they already have.
  """
  import Ecto.Query

  alias LearningPath.Repo
  alias LearningPath.Profiles.{Profile, ProfileSkill}

  def list_profiles, do: Repo.all(from p in Profile, order_by: [desc: p.updated_at, desc: p.id])

  def get_profile!(id) do
    Profile
    |> Repo.get!(id)
    |> Repo.preload([:goal_skill, skills: from(ps in ProfileSkill, preload: :skill)])
  end

  def create_profile(attrs) do
    %Profile{}
    |> Profile.changeset(attrs)
    |> Repo.insert()
  end

  def update_profile(%Profile{} = profile, attrs) do
    profile
    |> Profile.changeset(attrs)
    |> Repo.update()
  end

  def delete_profile(%Profile{} = profile), do: Repo.delete(profile)

  def change_profile(%Profile{} = profile, attrs \\ %{}), do: Profile.changeset(profile, attrs)

  def change_profile_skill(%ProfileSkill{} = profile_skill \\ %ProfileSkill{}, attrs \\ %{}),
    do: ProfileSkill.changeset(profile_skill, attrs)

  @doc "Adds a skill to the profile, or updates its level and years if it is already there."
  def put_skill(%Profile{id: profile_id}, attrs) do
    changeset = ProfileSkill.changeset(%ProfileSkill{profile_id: profile_id}, attrs)

    Repo.insert(changeset,
      on_conflict: {:replace, [:level, :years, :updated_at]},
      conflict_target: [:profile_id, :skill_id],
      returning: true
    )
  end

  @doc "Raises a skill to at least `level`, used when a learning step is completed."
  def raise_skill_level(%Profile{id: profile_id}, skill_id, level) do
    case Repo.get_by(ProfileSkill, profile_id: profile_id, skill_id: skill_id) do
      nil ->
        %ProfileSkill{profile_id: profile_id}
        |> ProfileSkill.changeset(%{skill_id: skill_id, level: level, years: 0})
        |> Repo.insert()

      %ProfileSkill{level: current} = profile_skill when current < level ->
        profile_skill |> Ecto.Changeset.change(level: level) |> Repo.update()

      profile_skill ->
        {:ok, profile_skill}
    end
  end

  @doc "Sets a skill to exactly `level`; level 0 removes it from the profile."
  def set_skill_level(%Profile{} = profile, skill_id, 0), do: remove_skill(profile, skill_id)

  def set_skill_level(%Profile{id: profile_id}, skill_id, level) do
    from(ps in ProfileSkill, where: ps.profile_id == ^profile_id and ps.skill_id == ^skill_id)
    |> Repo.update_all(set: [level: level, updated_at: DateTime.utc_now(:second)])

    :ok
  end

  def remove_skill(%Profile{id: profile_id}, skill_id) do
    from(ps in ProfileSkill, where: ps.profile_id == ^profile_id and ps.skill_id == ^skill_id)
    |> Repo.delete_all()

    :ok
  end

  @doc "Current level per skill id, for gap analysis. Missing skills are level 0."
  @spec levels(Profile.t()) :: %{integer() => 1..5}
  def levels(%Profile{id: profile_id}) do
    from(ps in ProfileSkill, where: ps.profile_id == ^profile_id, select: {ps.skill_id, ps.level})
    |> Repo.all()
    |> Map.new()
  end
end
