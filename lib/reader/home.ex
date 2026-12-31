defmodule Bonfire.RSS.Home do
  @moduledoc "Add private reader cards to the displayed interval without changing social cursors."
  alias Bonfire.RSS.Reader

  def mix_page(owner, posts, assigns, opts) do
    filters = assigns[:feed_filters] || %{}

    if is_map(filters) and is_binary(owner) and assigns[:feed_name] in [:my, "my"] and
         opts[:at] != 0 and
         Map.get(filters, :sort_by) in [nil, :date_created] and
         Map.get(filters, :sort_order) in [nil, :desc] do
      before = unless opts[:reset], do: assigns[:home_before]
      timed = Enum.map(posts, &{&1, timestamp(&1)})
      last = List.last(timed)
      more = Map.get(assigns[:page_info] || %{}, :end_cursor)
      since = if more && last, do: elem(last, 1)

      if (more && !last) || Enum.any?(timed, &is_nil(elem(&1, 1))) do
        {posts, before}
      else
        rows = Reader.entries(owner, home: true, before: before, since: since, limit: 100)
        {merge(timed, rows), since}
      end
    else
      {posts, assigns[:home_before]}
    end
  end

  def merge(timed, rows) do
    cards =
      Enum.map(rows, fn row ->
        {%{id: "rss-#{row.id}", home_card: Bonfire.RSS.Web.CardLive, entry: row}, row.published}
      end)

    (timed ++ cards) |> Enum.sort_by(&elem(&1, 1), {:desc, DateTime}) |> Enum.map(&elem(&1, 0))
  end

  defp timestamp(%{activity: %{id: id}}), do: Bonfire.Common.DatesTimes.date_from_pointer(id)
  defp timestamp(%{edge: edge}), do: timestamp(edge)
  defp timestamp(post), do: Bonfire.Common.DatesTimes.date_from_pointer(post)
end
