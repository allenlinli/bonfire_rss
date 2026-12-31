defmodule Bonfire.RSS.Metadata do
  @moduledoc "Public platform statistics. Network failures never prevent a feed from loading."

  def video_icon(%{metadata: %{"platform" => "peertube"}}), do: :peertube
  def video_icon(entry), do: platform(entry.url)

  def platform(url) do
    if URI.parse(url).path in [
         "/feeds/videos.xml",
         "/feeds/videos.rss",
         "/feeds/videos.rss2",
         "/feeds/videos.atom"
       ] and URI.parse(url).host not in ["www.youtube.com", "youtube.com", "m.youtube.com"] do
      :peertube
    else
      host_platform(url)
    end
  end

  defp host_platform(url) do
    case String.downcase(URI.parse(url).host || "") do
      host when host in ["vimeo.com", "www.vimeo.com"] ->
        :vimeo

      host when host in ["twitter.com", "x.com", "www.x.com", "www.twitter.com"] ->
        :x

      host when host in ["www.youtube.com", "m.youtube.com", "youtube.com", "youtu.be"] ->
        :youtube

      "loops.video" ->
        :loops

      "bsky.app" ->
        :bluesky

      _ ->
        :rss
    end
  end

  def media(base, item, guid) do
    case platform(base) do
      :peertube ->
        thumb =
          attribute(item, "media:thumbnail", "url") ||
            attribute(child(item, "media:group"), "media:thumbnail", "url")

        image =
          with url when is_binary(url) <- thumb,
               {:ok, %URI{scheme: "https", host: host, userinfo: nil}} <- URI.new(url),
               true <- is_binary(host) and host == URI.parse(base).host do
            url
          else
            _ -> nil
          end

        compact(%{
          "platform" => "peertube",
          "thumb" => image,
          "views" =>
            number(attribute(child(item, "media:community"), "media:statistics", "views"))
        })

      :youtube ->
        group = child(item, "media:group")
        community = child(group, "media:community")

        case child(item, "yt:videoId") do
          {_, _, [id]} when is_binary(id) ->
            if Regex.match?(~r/^[a-zA-Z0-9_-]{11}$/, id) do
              compact(%{
                "id" => id,
                "thumb" => "https://i.ytimg.com/vi/#{id}/hqdefault.jpg",
                "views" => number(attribute(community, "media:statistics", "views")),
                "ratings" => number(attribute(community, "media:starRating", "count"))
              })
            else
              %{}
            end

          _ ->
            %{}
        end

      :bluesky ->
        if is_binary(guid) and
             Regex.match?(
               ~r|^at://did:[a-z0-9:.%_-]+/app\.bsky\.feed\.post/[a-zA-Z0-9_-]+$|,
               guid
             ), do: %{"id" => guid}, else: %{}

      _ ->
        %{}
    end
  end

  defp child({_, _, nodes}, tag), do: Enum.find(nodes, &match?({^tag, _, _}, &1))
  defp child(_, _), do: nil

  defp attribute(node, tag, key) do
    with {_, attrs, _} <- child(node, tag), {_, v} <- List.keyfind(attrs, key, 0), do: v
  end

  defp number(v) when is_integer(v) and v >= 0, do: v

  defp number(v) when is_binary(v) and byte_size(v) <= 19 do
    case Integer.parse(v) do
      {n, ""} when n >= 0 -> n
      _ -> nil
    end
  end

  defp number(_), do: nil
  defp compact(map), do: Map.reject(map, fn {_, v} -> is_nil(v) end)

  def enrich(feed, get \\ &fetch/2) do
    platform = platform(feed.url)

    stats =
      feed.entries
      |> Enum.map(& &1.metadata["id"])
      |> Enum.reject(&is_nil/1)
      |> Enum.chunk_every(25)
      |> Enum.flat_map(&batch(platform, &1, get))
      |> Map.new()

    %{
      feed
      | entries:
          Enum.map(feed.entries, fn e ->
            %{e | metadata: Map.merge(e.metadata, Map.get(stats, e.metadata["id"], %{}))}
          end)
    }
  end

  defp batch(:bluesky, ids, get) do
    query = URI.encode_query(Enum.map(ids, &{"uris", &1}))
    response = get.("https://public.api.bsky.app/xrpc/app.bsky.feed.getPosts?" <> query, [])

    for %{"uri" => id} = post <- List.wrap(response["posts"]), id in ids do
      {id,
       compact(%{
         "likes" => number(post["likeCount"]),
         "replies" => number(post["replyCount"]),
         "reposts" => number(post["repostCount"])
       })}
    end
  end

  defp batch(:youtube, ids, get) do
    case Bonfire.RSS.Accounts.provider("youtube") do
      nil -> []
      mod -> mod.statistics(ids, get)
    end
  end

  defp batch(_, _, _), do: []

  defp fetch(url, headers) do
    case Req.get(url,
           headers: headers,
           plugins: [&Bonfire.Common.HTTP.SSRF.attach/1],
           redirect: false,
           retry: false,
           receive_timeout: 5000
         ) do
      {:ok, %{status: 200, body: body}} when is_map(body) -> body
      _ -> %{}
    end
  rescue
    _ -> %{}
  end
end
