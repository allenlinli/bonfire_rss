defmodule Bonfire.RSS.Web.CardLive do
  use Bonfire.UI.Common.Web, :stateless_component
  import Bonfire.RSS.Web.Icons
  alias Bonfire.RSS.Metadata
  prop(entry, :map, required: true)
  prop(interactive, :boolean, default: false)

  def number(n), do: Integer.to_string(n) |> String.replace(~r/\B(?=(\d{3})+(?!\d))/, ",")

  defp stats(m) do
    for {key, label} <- [views: "觀看", likes: "讚", ratings: "評分", replies: "回覆", reposts: "轉發"],
        key != :ratings or is_nil(m["likes"]),
        n = m[to_string(key)],
        is_integer(n) do
      {key, label, number(n)}
    end
  end
end
