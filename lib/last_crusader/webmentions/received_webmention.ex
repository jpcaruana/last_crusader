defmodule LastCrusader.Webmentions.ReceivedWebmention do
  @moduledoc false
  use Ecto.Schema

  @type t :: %__MODULE__{
          id: integer() | nil,
          source: String.t() | nil,
          target: String.t() | nil,
          status: :pending | :valid | :invalid,
          attempt: pos_integer(),
          inserted_at: NaiveDateTime.t() | nil
        }

  schema "received_webmentions" do
    field(:source, :string)
    field(:target, :string)
    field(:status, Ecto.Enum, values: [:pending, :valid, :invalid], default: :pending)
    field(:attempt, :integer, default: 1)
    timestamps(type: :naive_datetime, updated_at: false)
  end
end
