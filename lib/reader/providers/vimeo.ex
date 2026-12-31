defmodule Bonfire.RSS.Providers.Vimeo do
  def discover(path) do
    case Regex.run(~r"^/(?:channels/([a-zA-Z0-9_-]+)|user([0-9]+))/?$", path) do
      [_, "", user] -> vimeo_feed("users/" <> user, "user" <> user)
      [_, channel] -> vimeo_feed("channels/" <> channel, "channels/" <> channel)
      _ -> {:error, :vimeo_url}
    end
  end

  defp vimeo_feed(resource, path) do
    with token when is_binary(token) and token != "" <- System.get_env("BONFIRE_RSS_VIMEO_TOKEN"),
         {:ok, %{status: 200, body: %{"data" => items}}} when is_list(items) <-
           Req.get("https://api.vimeo.com/" <> resource <> "/videos",
             params: [
               per_page: 25,
               sort: "date",
               direction: "desc",
               fields:
                 "uri,name,privacy.view,release_time,created_time,pictures.sizes,stats.plays,metadata.connections.likes.total,user.name"
             ],
             auth: {:bearer, token},
             redirect: false,
             retry: false,
             receive_timeout: 10000
           ) do
      vimeo_items(items, path)
    else
      nil -> {:error, :vimeo_token}
      "" -> {:error, :vimeo_token}
      _ -> {:error, :fetch}
    end
  rescue
    _ -> {:error, :fetch}
  end

  def vimeo_items(items, path) do
    entries =
      for %{"uri" => "/videos/" <> id, "privacy" => %{"view" => "anybody"}, "name" => title} = v <-
            items,
          is_binary(title),
          Regex.match?(~r/^\d+\z/, id) do
        sizes = get_in(v, ["pictures", "sizes"]) || []

        thumb =
          for %{"width" => w, "link" => "https://i.vimeocdn.com/" <> _ = link} <- sizes,
              is_integer(w),
              do: {abs(w - 640), link}

        {_, image} = Enum.min(thumb, fn -> {0, nil} end)

        stats = %{
          "views" => get_in(v, ["stats", "plays"]),
          "likes" => get_in(v, ["metadata", "connections", "likes", "total"])
        }

        metadata = Map.filter(stats, fn {_, n} -> is_integer(n) and n >= 0 end)

        %{
          url: "https://vimeo.com/" <> id,
          title: String.slice(title, 0, 350),
          metadata: if(image, do: Map.put(metadata, "thumb", image), else: metadata),
          key: Base.encode16(:crypto.hash(:sha256, "vimeo:" <> id)),
          published:
            Bonfire.RSS.Source.date(
              v["release_time"] || v["created_time"],
              DateTime.utc_now(:second)
            )
        }
      end

    {:ok,
     %{
       url: "https://vimeo.com/" <> path,
       title: "Vimeo · " <> List.last(String.split(path, "/")),
       entries: Enum.uniq_by(entries, & &1.key)
     }}
  end
end
