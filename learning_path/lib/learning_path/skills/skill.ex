defmodule LearningPath.Skills.Skill do
  @moduledoc """
  A node in the skill graph. `parent_id` points at the broader skill that should
  be learned first (JavaScript before TypeScript), so the graph doubles as a
  prerequisite tree.
  """
  use Ecto.Schema
  import Ecto.Changeset

  @type t :: %__MODULE__{}

  schema "skills" do
    field :name, :string
    field :custom, :boolean, default: false

    belongs_to :parent, __MODULE__
    has_many :children, __MODULE__, foreign_key: :parent_id

    timestamps(type: :utc_datetime)
  end

  def changeset(skill, attrs) do
    skill
    |> cast(attrs, [:name, :parent_id])
    |> update_change(:name, &String.trim/1)
    |> validate_required([:name])
    |> validate_length(:name, max: 80)
    |> unique_constraint(:name,
      name: :skills_lower_name_index,
      message: "is already in the skill graph"
    )
    |> foreign_key_constraint(:parent_id)
  end
end
