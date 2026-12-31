defmodule Bonfire.RSS.VideoTest do
  use ExUnit.Case, async: false
  alias Bonfire.RSS.{Reader, Source}

  if is_nil(Bonfire.RSS.Accounts.provider("youtube")),
    do: @tag(skip: "optional youtube connector not installed")

  test "batch inserts once per user and preserves preferences" do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(Bonfire.Common.Config.repo())
    row = %{title: "A", id: "UCBR8-60-B28hp2BmDPdntcQ"}
    assert {:ok, 1} = Reader.import_youtube("test-video", [row, row, %{row | id: "bad"}])
    [s] = Reader.subscriptions("test-video")
    refute s.home
    Reader.set_visible("test-video", s.id, false)
    assert {:ok, 0} = Reader.import_youtube("test-video", [row])
    assert [%{visible: false}] = Reader.subscriptions("test-video")
    assert {:ok, 1} = Reader.import_youtube("test-other", [row])
  end

  test "PeerTube channels and thumbnails" do
    assert {:ok, url} = Source.resolve("https://example.com/c/demo/videos")
    assert url == "https://example.com/feeds/videos.xml?videoChannelName=demo"

    assert {:ok, %{entries: [row]}} =
             Source.parse(
               ~s(<rss><channel><item><link>https://example.com/w/abc</link><media:thumbnail url="https://example.com/a.jpg"/><media:community><media:statistics views="45"/></media:community></item></channel></rss>),
               url
             )

    assert row.metadata == %{
             "platform" => "peertube",
             "thumb" => "https://example.com/a.jpg",
             "views" => 45
           }
  end

  test "only public Vimeo films" do
    video = %{
      "privacy" => %{"view" => "anybody"},
      "name" => "Film",
      "uri" => "/videos/123",
      "stats" => %{"plays" => 42},
      "pictures" => %{
        "sizes" => [%{"link" => "https://i.vimeocdn.com/video/1.jpg", "width" => 640}]
      }
    }

    assert {:ok, %{entries: [row]}} =
             Bonfire.RSS.Providers.Vimeo.vimeo_items(
               [video, %{video | "uri" => "/videos/456", "privacy" => %{"view" => "nobody"}}],
               "channels/staffpicks"
             )

    assert row.url == "https://vimeo.com/123"
    assert row.metadata["views"] == 42
    assert row.metadata["thumb"] == "https://i.vimeocdn.com/video/1.jpg"
  end

  test "Loops uses the public profile and skips sensitive clips" do
    clip = %{
      "shortcode" => "abc-1",
      "is_sensitive" => false,
      "caption" => "clip",
      "created_at" => "2026-01-01T00:00:00Z",
      "likes" => 3,
      "comments" => 1,
      "media" => %{"thumbnail" => "https://loopsusercontent.com/test.jpg"}
    }

    fetch = fn url ->
      data =
        case url do
          "https://loops.video/api/v1/account/username/example" ->
            %{"id" => "123"}

          "https://loops.video/api/v1/feed/account/123?sort=Latest" ->
            [clip, clip, %{clip | "shortcode" => "private", "is_sensitive" => true}]
        end

      {:ok, {url, Jason.encode!(%{data: data})}}
    end

    assert {:ok, %{entries: [row]}} = Source.discover("https://loops.video/@example", fetch)
    assert row.url == "https://loops.video/v/abc-1"
    assert row.metadata["likes"] == 3
    refute Map.has_key?(row.metadata, "views")
    assert {:error, :loops} = Source.discover("https://loops.video/@example/bad", fetch)
  end
end
