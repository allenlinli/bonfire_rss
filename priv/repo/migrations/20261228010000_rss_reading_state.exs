defmodule Bonfire.RSS.ReadingState do
  use Ecto.Migration

  def change do
    alter table(:rss_entries) do
      add(:metadata, :map, null: false, default: %{})
      add(:seen, :boolean, null: false, default: false)
      add(:saved, :boolean, null: false, default: false)
    end
  end
end
