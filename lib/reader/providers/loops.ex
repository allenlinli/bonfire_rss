defmodule Bonfire.RSS.Providers.Loops do
  @moduledoc "Public Loops profiles. No cookies or account tokens."
  @api "https://loops.video/api/v1/"
  def discover("/@" <> handle, fetch) do
    name = String.trim_trailing(handle, "/")

    with true <- Regex.match?(~r/^[a-zA-Z0-9_.-]{1,80}\z/, name),
         {:ok, {_, profile}} <- fetch.(@api <> "account/username/" <> name),
         {:ok, %{"data" => %{"id" => id}}} when is_binary(id) <- Jason.decode(profile),
         true <- Regex.match?(~r/^\d+\z/, id),
         {:ok, {_, feed}} <- fetch.(@api <> "feed/account/" <> id <> "?sort=Latest"),
         {:ok, %{"data" => videos}} when is_list(videos) <- Jason.decode(feed) do
      rows =
        for %{"shortcode" => code, "created_at" => time, "is_sensitive" => false} = v <- videos,
            is_binary(code) and is_binary(time),
            Regex.match?(~r/^[a-zA-Z0-9_-]+\z/, code),
            {:ok, dt, _} <- [DateTime.from_iso8601(time)] do
          stats =
            Map.filter(
              %{"likes" => v["likes"], "replies" => v["comments"], "views" => v["views"]},
              fn {_, n} -> is_integer(n) and n >= 0 end
            )

          meta =
            case v["media"] do
              %{"thumbnail" => "https://loopsusercontent.com/" <> _ = thumb} ->
                Map.put(stats, "thumb", thumb)

              _ ->
                stats
            end

          label = if is_binary(v["caption"]), do: String.trim(v["caption"]), else: ""

          %{
            metadata: meta,
            key: Base.encode16(:crypto.hash(:sha256, "loops:" <> code)),
            url: "https://loops.video/v/" <> code,
            title: if(label == "", do: "@" <> name, else: String.slice(label, 0, 350)),
            published: DateTime.truncate(dt, :second)
          }
        end

      {:ok,
       %{
         title: "@" <> name,
         url: "https://loops.video/@" <> name,
         entries: Enum.uniq_by(rows, & &1.key)
       }}
    else
      _ -> {:error, :loops}
    end
  end

  def discover(_, _), do: {:error, :loops}
end
