defmodule LearningPath.Coach.Message do
  @moduledoc """
  One turn of the conversation about the order of the path.

  Coach turns carry a `verdict`, the `source` that produced them (`:llm` or
  the offline `:rules` referee), the error that caused a fallback, and an
  optional `proposal`: a full order of unfinished step skill ids that the user
  can apply or dismiss.
  """
  use Ecto.Schema
  import Ecto.Changeset

  @type t :: %__MODULE__{}

  schema "coach_messages" do
    field :role, Ecto.Enum, values: [:user, :coach]
    field :content, :string
    field :verdict, Ecto.Enum, values: [:agree, :disagree, :compromise, :explain]
    field :source, Ecto.Enum, values: [:llm, :rules]
    field :error, :string
    field :proposal, {:array, :integer}
    field :proposal_status, Ecto.Enum, values: [:pending, :applied, :dismissed, :stale]

    belongs_to :profile, LearningPath.Profiles.Profile

    timestamps(type: :utc_datetime)
  end

  def user_changeset(message, attrs) do
    message
    |> cast(attrs, [:content])
    |> update_change(:content, &String.trim/1)
    |> validate_required([:content])
    |> validate_length(:content, max: 1_000)
    |> put_change(:role, :user)
  end

  def coach_changeset(message, attrs) do
    message
    |> cast(attrs, [:content, :verdict, :source, :error, :proposal])
    |> validate_required([:content, :verdict, :source])
    |> put_change(:role, :coach)
    |> put_proposal_status()
  end

  defp put_proposal_status(changeset) do
    case get_field(changeset, :proposal) do
      [_ | _] -> put_change(changeset, :proposal_status, :pending)
      _ -> changeset
    end
  end
end
