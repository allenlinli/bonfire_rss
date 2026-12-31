defmodule Bonfire.RSS.Subscription do
  use Ecto.Schema

  schema "rss_subscriptions" do
    field(:owner, :string)
    field(:url, :string)
    field(:title, :string)
    field(:platform, :string, default: "rss")
    field(:visible, :boolean, default: true)
    field(:home, :boolean, default: false)
    field(:failed, :boolean, default: false)
  end
end

defmodule Bonfire.RSS.Entry do
  use Ecto.Schema

  schema "rss_entries" do
    belongs_to(:subscription, Bonfire.RSS.Subscription)
    field(:seen, :boolean, default: false)
    field(:saved, :boolean, default: false)
    field(:metadata, :map, default: %{})
    field(:key, :string)
    field(:title, :string)
    field(:url, :string)
    field(:published, :utc_datetime)
    field(:source, :string, virtual: true)
  end
end

defmodule Bonfire.RSS.Reader do
  import Ecto.Query
  alias Bonfire.RSS.{Entry, Subscription, Source}
  defp repo, do: Bonfire.Common.Config.repo()

  defp owned(owner) when is_binary(owner) and owner != "" do
    from(s in Subscription, where: s.owner == ^owner)
  end

  def subscriptions(owner), do: repo().all(from(s in owned(owner), order_by: s.title))

  def subscribe(owner, url) when is_binary(owner) and owner != "" do
    with {:ok, feed} <- Source.discover(url),
         {:ok, sub} <- save(owner, Bonfire.RSS.Metadata.enrich(feed)) do
      Bonfire.RSS.Tick.schedule()
      {:ok, sub}
    end
  end

  def import_youtube(owner, rows) when is_binary(owner) and owner != "" and is_list(rows) do
    case Bonfire.RSS.Accounts.provider("youtube") do
      nil -> {:error, :not_installed}
      mod -> import_subscriptions(owner, "youtube", mod.subscriptions(rows))
    end
  end

  defp import_subscriptions(owner, platform, rows) do
    items =
      Enum.map(
        rows,
        &Map.merge(&1, %{
          owner: owner,
          platform: platform,
          home: false,
          visible: true,
          failed: false
        })
      )

    repo().transaction(fn ->
      {count, added} =
        repo().insert_all(Subscription, Enum.uniq_by(items, & &1.url),
          on_conflict: :nothing,
          conflict_target: [:owner, :url],
          returning: [:id]
        )

      if count > 0 do
        added |> Enum.map(&Bonfire.RSS.Worker.new(%{subscription_id: &1.id})) |> Oban.insert_all()
        Bonfire.RSS.Tick.schedule()
      end

      count
    end)
  end

  def save(owner, feed) when is_binary(owner) and owner != "" do
    repo().transaction(fn ->
      sub =
        repo().insert!(
          %Subscription{
            owner: owner,
            url: feed.url,
            title: feed.title,
            platform: to_string(Bonfire.RSS.Metadata.platform(feed.url))
          },
          on_conflict: [set: [title: feed.title, failed: false]],
          conflict_target: [:owner, :url],
          returning: true
        )

      store(sub, feed)
    end)
  end

  defp store(sub, feed) do
    rows = Enum.map(feed.entries, &Map.put(&1, :subscription_id, sub.id))

    repo().insert_all(Entry, rows,
      conflict_target: [:subscription_id, :key],
      on_conflict:
        from(e in Entry,
          update: [
            set: [
              title: fragment("EXCLUDED.title"),
              url: fragment("EXCLUDED.url"),
              metadata: fragment("? || EXCLUDED.metadata", e.metadata)
            ]
          ]
        )
    )

    sub
  end

  def set_home(owner, id, enabled) when is_boolean(enabled) do
    repo().update_all(from(s in owned(owner), where: s.id == ^id), set: [home: enabled])
  end

  def unsubscribe(owner, id), do: repo().delete_all(from(s in owned(owner), where: s.id == ^id))

  defp hidden(owner) when is_binary(owner) and owner != "" do
    from(h in "rss_hidden_platforms", where: h.owner == ^owner, select: h.platform)
  end

  def hidden_platforms(owner), do: repo().all(hidden(owner))

  def set_platform(owner, platform, visible)
      when is_binary(owner) and owner != "" and
             platform in ~w(youtube bluesky peertube loops vimeo x rss) and
             is_boolean(visible) do
    if visible do
      repo().delete_all(
        from(h in "rss_hidden_platforms", where: h.owner == ^owner and h.platform == ^platform)
      )
    else
      repo().insert_all("rss_hidden_platforms", [%{owner: owner, platform: platform}],
        on_conflict: :nothing
      )
    end
  end

  def set_visible(owner, id, visible) when is_boolean(visible) do
    repo().update_all(from(s in owned(owner), where: s.id == ^id), set: [visible: visible])
  end

  defp scope(owner, opts) do
    subs = from(s in owned(owner), where: s.visible and s.platform not in subquery(hidden(owner)))
    query = from(e in Entry, join: s in ^subs, on: e.subscription_id == s.id)
    query = if id = opts[:source], do: where(query, [e], e.subscription_id == ^id), else: query

    query =
      case opts[:filter] do
        "unread" -> where(query, [e], not e.seen)
        "saved" -> where(query, [e], e.saved)
        "seen" -> where(query, [e], e.seen)
        _ -> query
      end

    case String.trim(opts[:search] || "") do
      "" ->
        query

      term ->
        where(
          query,
          [e, s],
          fragment(
            "strpos(lower(?),lower(?)) > 0 OR strpos(lower(?),lower(?)) > 0",
            e.title,
            ^term,
            s.title,
            ^term
          )
        )
    end
  end

  def counts(owner) do
    repo().one(
      from([e, s] in scope(owner, []),
        select: %{
          all: count(e.id),
          unread: filter(count(e.id), not e.seen),
          saved: filter(count(e.id), e.saved)
        }
      )
    )
  end

  def flag(owner, id, field, value) when field in [:seen, :saved] and is_boolean(value) do
    repo().update_all(where(scope(owner, []), [e], e.id == ^id), set: [{field, value}])
  end

  def mark_read(owner, opts),
    do: repo().update_all(where(scope(owner, opts), [e], not e.seen), set: [seen: true])

  def entries(owner, opts \\ []) do
    query =
      from([e, s] in scope(owner, opts),
        order_by: [desc: e.published, desc: e.id],
        select: %{e | source: s.title}
      )

    query = if opts[:home], do: where(query, [e, s], s.home), else: query
    query = if t = opts[:before], do: where(query, [e], e.published < ^t), else: query
    query = if t = opts[:since], do: where(query, [e], e.published >= ^t), else: query

    query =
      case opts[:cursor] do
        nil ->
          query

        {t, id} ->
          where(query, [e], e.published < ^t or (e.published == ^t and e.id < ^id))
      end

    repo().all(limit(query, ^(opts[:limit] || 30)))
  end

  def any?, do: repo().exists?(Subscription)
  def ids, do: repo().all(from(s in Subscription, select: s.id))

  def refresh(id) do
    if sub = repo().get(Subscription, id) do
      case Source.discover(sub.url) do
        {:ok, feed} ->
          feed = Bonfire.RSS.Metadata.enrich(feed)

          repo().transaction(fn ->
            case repo().update_all(from(s in Subscription, where: s.id == ^id),
                   set: [title: feed.title, failed: false]
                 ) do
              {1, _} -> store(sub, feed)
              _ -> :removed
            end
          end)

        _ ->
          repo().update_all(from(s in Subscription, where: s.id == ^id), set: [failed: true])
      end
    end

    :ok
  end
end
