defmodule LearningPath.Skills do
  @moduledoc """
  The skill graph: the 100 skills from `priv/skills.json` plus any custom
  skills users add.
  """
  import Ecto.Query

  alias LearningPath.Repo
  alias LearningPath.Skills.{Graph, Skill}

  @spec list_skills() :: [Skill.t()]
  def list_skills, do: Repo.all(from s in Skill, order_by: s.name)

  @spec graph() :: Graph.t()
  def graph, do: Graph.new(list_skills())

  def get_skill!(id), do: Repo.get!(Skill, id)

  def change_skill(%Skill{} = skill \\ %Skill{}, attrs \\ %{}), do: Skill.changeset(skill, attrs)

  @doc "Adds a user-defined skill, optionally under an existing parent."
  def create_custom_skill(attrs) do
    %Skill{custom: true}
    |> Skill.changeset(attrs)
    |> Repo.insert()
  end

  @doc "Only custom skills can be deleted; the imported graph is read-only."
  def delete_custom_skill(%Skill{custom: true} = skill), do: Repo.delete(skill)
  def delete_custom_skill(%Skill{}), do: {:error, :not_custom}

  @doc """
  Upserts the skill graph from a JSON file shaped like `[%{id, name, parent_id}]`.
  Safe to run repeatedly; custom skills are left alone.
  """
  @spec import_graph(Path.t()) :: {non_neg_integer(), nil}
  def import_graph(path \\ default_graph_path()) do
    now = DateTime.utc_now(:second)

    rows =
      path
      |> File.read!()
      |> Jason.decode!()
      |> Enum.map(fn %{"id" => id, "name" => name, "parent_id" => parent_id} ->
        %{
          id: id,
          name: name,
          parent_id: parent_id,
          custom: false,
          inserted_at: now,
          updated_at: now
        }
      end)

    Repo.insert_all(Skill, rows,
      on_conflict: {:replace, [:name, :parent_id, :updated_at]},
      conflict_target: :id
    )
  end

  def default_graph_path, do: Application.app_dir(:learning_path, "priv/skills.json")
end
