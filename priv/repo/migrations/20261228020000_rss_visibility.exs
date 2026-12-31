defmodule Bonfire.RSS.Visibility do
  use Ecto.Migration

  def up do
    alter table(:rss_subscriptions) do
      add(:platform, :string, null: false, default: "rss")
      add(:visible, :boolean, null: false, default: true)
    end

    create table(:rss_hidden_platforms, primary_key: false) do
      add(:owner, :string, primary_key: true)
      add(:platform, :string, primary_key: true)
    end

    execute("""
    UPDATE rss_subscriptions SET platform = CASE
      WHEN url ~* '^https?://((www|m)[.])?(youtube[.]com|youtu[.]be)/' THEN 'youtube'
      WHEN url ~* '^https?://bsky[.]app/' THEN 'bluesky'
      WHEN url ~* '^https?://(www[.])?vimeo[.]com/' THEN 'vimeo'
      WHEN url ~* '^https?://(www[.])?(twitter|x)[.]com/' THEN 'x'
      ELSE 'rss' END
    """)
  end

  def down do
    drop(table(:rss_hidden_platforms))

    alter table(:rss_subscriptions) do
      remove(:platform)
      remove(:visible)
    end
  end
end
