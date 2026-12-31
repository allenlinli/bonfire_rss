defmodule Bonfire.RSS.Source do
  @moduledoc "Discover a public feed and extract plain-text cards without publishing social objects."
  @limit 4_000_000

  def discover(url, fetch \\ &request/1) do
    url = String.trim(url)

    case URI.parse(url) do
      %URI{host: host, scheme: scheme, userinfo: nil, path: path}
      when host in ["vimeo.com", "www.vimeo.com"] and scheme in ["http", "https"] ->
        Bonfire.RSS.Providers.Vimeo.discover(path || "")

      %URI{host: "loops.video", scheme: "https", userinfo: nil, path: path} ->
        Bonfire.RSS.Providers.Loops.discover(path, fetch)

      _ ->
        discover_feed(url, fetch)
    end
  end

  defp discover_feed(url, fetch) do
    with {:ok, url} <- resolve(url),
         {:ok, {base, body}} <- fetch.(url) do
      case parse(body, base) do
        {:ok, feed} ->
          {:ok, feed}

        _ ->
          with {:ok, link} <- alternate(body, base),
               {:ok, {final, xml}} <- fetch.(link),
               do: parse(xml, final)
      end
    end
  end

  def resolve(url) do
    case URI.new(url) do
      {:ok, %URI{scheme: scheme, host: host, userinfo: nil} = uri}
      when scheme in ["https", "http"] and is_binary(host) and host != "" and
             byte_size(url) <= 2048 ->
        uri = %{uri | fragment: nil}

        case {host, uri.path} do
          {yt, "/channel/" <> id}
          when yt in ["www.youtube.com", "youtube.com", "m.youtube.com"] ->
            if Regex.match?(~r/^UC[\w-]{22}\/?$/, id),
              do:
                {:ok,
                 "https://www.youtube.com/feeds/videos.xml?channel_id=" <>
                   String.trim_trailing(id, "/")},
              else: {:error, :channel}

          {_, "/c/" <> path} ->
            case Regex.run(~r|^([a-zA-Z0-9_.@-]+)(?:/videos)?/?$|, path) do
              [_, name] ->
                {:ok,
                 URI.to_string(%{
                   uri
                   | path: "/feeds/videos.xml",
                     query: URI.encode_query(%{videoChannelName: name})
                 })}

              _ ->
                {:ok, URI.to_string(uri)}
            end

          {"bsky.app", "/profile/" <> profile} ->
            case String.split(profile, "/", trim: true) do
              [account] -> {:ok, "https://bsky.app/profile/#{account}/rss"}
              [_, "rss"] -> {:ok, URI.to_string(uri)}
              _ -> {:error, :profile}
            end

          _ ->
            {:ok, URI.to_string(uri)}
        end

      _ ->
        {:error, :url}
    end
  end

  defp alternate(body, base) do
    with {:ok, doc} <- Floki.parse_document(body) do
      Floki.find(doc, "link[rel~=alternate][href]")
      |> Enum.find_value({:error, :no_feed}, fn tag ->
        if List.first(Floki.attribute(tag, "type")) in [
             "application/rss+xml",
             "application/atom+xml"
           ] do
          case absolute(base, hd(Floki.attribute(tag, "href"))) do
            nil -> nil
            url -> resolve(url)
          end
        end
      end)
    end
  end

  defp request(url), do: request(url, 4)

  defp request(url, remaining) do
    opts = [
      plugins: [&Bonfire.Common.HTTP.SSRF.attach/1],
      decode_body: false,
      retry: false,
      redirect: false,
      compressed: false,
      receive_timeout: 15_000,
      into: fn {:data, chunk}, {req, resp} ->
        body = resp.body || ""

        if byte_size(body) + byte_size(chunk) > @limit,
          do: {:halt, {req, %{resp | body: :too_large}}},
          else: {:cont, {req, %{resp | body: body <> chunk}}}
      end
    ]

    opts = Keyword.merge(opts, Application.get_env(:bonfire_rss, :req_options, []))

    case Req.request(Req.new([url: url] ++ opts)) do
      {:ok, %{status: 200, body: body}} when is_binary(body) and byte_size(body) <= @limit ->
        {:ok, {url, body}}

      {:ok, %{status: status} = response}
      when status in [301, 302, 303, 307, 308] and remaining > 0 ->
        with [location | _] <- Req.Response.get_header(response, "location"),
             next when is_binary(next) <- absolute(url, location) do
          request(next, remaining - 1)
        else
          _ -> {:error, :redirect}
        end

      _ ->
        {:error, :fetch}
    end
  rescue
    _ -> {:error, :fetch}
  end

  def parse(xml, base, now \\ DateTime.utc_now(:second)) do
    with false <- String.contains?(xml, "<!DOCTYPE"),
         {:ok, root} <- Saxy.SimpleForm.parse_string(xml),
         {_, _, _} = feed <- channel(root) do
      entries =
        for {tag, _, _} = item <- elem(feed, 2),
            tag in ["entry", "item"],
            entry = card(item, base, now),
            entry != nil,
            do: entry

      {:ok,
       %{
         url: base,
         title: String.slice(value(feed, ["title"]) || URI.parse(base).host, 0, 200),
         entries: entries |> Enum.uniq_by(& &1.key) |> Enum.take(200)
       }}
    else
      _ -> {:error, :invalid_feed}
    end
  end

  defp channel({"feed", _, _} = node), do: node

  defp channel({"rss", _, nodes}),
    do: List.keyfind(nodes |> Enum.filter(&is_tuple/1), "channel", 0)

  defp channel(_), do: nil

  defp card({_, _, nodes} = item, base, now) do
    link =
      Enum.find_value(nodes, fn
        {"link", attrs, _} = node ->
          if attr(attrs, "rel") in [nil, "alternate"],
            do: absolute(base, attr(attrs, "href") || plain(node))

        _ ->
          nil
      end)

    id = value(item, ["guid", "id"])
    url = link || (id && String.starts_with?(id, ["http://", "https://"]) && absolute(base, id))

    if url do
      title = value(item, ["title", "description", "summary", "content"]) || url

      %{
        metadata: Bonfire.RSS.Metadata.media(base, item, id),
        key: Base.encode16(:crypto.hash(:sha256, id || url)),
        url: url,
        title: String.slice(title, 0, 350),
        published: date(value(item, ["published", "pubDate", "dc:date", "updated"]), now)
      }
    end
  end

  defp absolute(_, nil), do: nil
  defp absolute(_, href) when byte_size(href) > 2048, do: nil

  defp absolute(base, href) do
    case URI.merge(base, href) do
      %URI{scheme: s, host: h, userinfo: nil} = uri
      when s in ["http", "https"] and is_binary(h) and h != "" ->
        if byte_size(URI.to_string(uri)) <= 2048, do: URI.to_string(uri)

      _ ->
        nil
    end
  rescue
    ArgumentError -> nil
  end

  defp attr(attrs, key), do: Enum.find_value(attrs, fn {k, v} -> if k == key, do: v end)

  defp value({_, _, nodes}, keys) do
    Enum.find_value(keys, fn key ->
      Enum.find_value(nodes, fn
        {^key, _, _} = node -> plain(node)
        _ -> nil
      end)
    end)
  end

  defp plain({_, _, nodes}) do
    text = nodes |> Enum.map_join("", &text/1) |> String.trim()
    if text != "", do: text
  end

  defp text({_, _, nodes}), do: Enum.map_join(nodes, "", &text/1)
  defp text(string), do: string

  def date(nil, now), do: now

  def date(s, now) do
    case DateTime.from_iso8601(s) do
      {:ok, dt, _} -> DateTime.truncate(dt, :second)
      _ -> rfc822(s, now)
    end
  end

  defp rfc822(s, now) do
    with [_, d, m, y, t, z] <-
           Regex.run(
             ~r/^(?:\w+,\s*)?(\d{1,2}) (\w{3}) (\d{4}) (\d\d:\d\d(?::\d\d)?) (GMT|UTC|[+-]\d{4})$/,
             s
           ),
         i when is_integer(i) <-
           Enum.find_index(~w(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec), &(&1 == m)),
         t = if(byte_size(t) == 5, do: t <> ":00", else: t),
         zone = if(z in ["GMT", "UTC"], do: "Z", else: z),
         {:ok, dt, _} <- DateTime.from_iso8601("#{y}-#{pad(i + 1)}-#{pad(d)}T#{t}#{zone}") do
      dt
    else
      _ -> now
    end
  end

  defp pad(n), do: String.pad_leading(to_string(n), 2, "0")
end
