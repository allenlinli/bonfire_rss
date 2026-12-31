defmodule Bonfire.RSS.CreateReader do
  use Ecto.Migration

  def change do
    create table(:rss_subscriptions) do
      add(:owner, :string, null: false)
      add(:url, :text, null: false)
      add(:title, :text, null: false)
      add(:home, :boolean, null: false, default: false)
      add(:failed, :boolean, null: false, default: false)
    end

    create(unique_index(:rss_subscriptions, [:owner, :url]))

    create table(:rss_entries) do
      add(:subscription_id, references(:rss_subscriptions, on_delete: :delete_all), null: false)
      add(:key, :string, null: false)
      add(:title, :text, null: false)
      add(:url, :text, null: false)
      add(:published, :utc_datetime, null: false)
    end

    create(unique_index(:rss_entries, [:subscription_id, :key]))
    create(index(:rss_entries, [:subscription_id, :published, :id]))
  end
end
