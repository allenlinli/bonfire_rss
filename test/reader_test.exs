defmodule Bonfire.RSS.ReaderTest do
  use ExUnit.Case, async: false
  @moduletag :backend
  alias Bonfire.RSS.{Reader, Source}
  @url "https://example.org/feed"
  @rss """
  <rss version="2.0"><channel><title>News</title>
    <item><guid>1</guid><title>One &amp; Two</title><link>/story</link><pubDate>Thu, 1 Jan 2026 08:00:00 +0800</pubDate></item>
    <item><guid>1</guid><link>/duplicate</link></item>
    <item><link>javascript:alert(1)</link></item>
  </channel></rss>
  """

  test "finds relative feed links, deduplicates GUIDs and rejects unsafe links" do
    html = ~s(<link rel="alternate" href="/feed" type="application/rss+xml">)

    assert {:ok, %{entries: [entry]}} =
             Source.discover("https://example.org", fn url ->
               {:ok, {url, if(url == @url, do: @rss, else: html)}}
             end)

    assert entry.title == "One & Two"
    assert entry.url == "https://example.org/story"
    assert entry.published == ~U[2026-01-01 00:00:00Z]
  end

  test "YouTube and Bluesky profile links" do
    id = "UCabcdefghijklmnopqrstuv"

    assert {:ok, "https://www.youtube.com/feeds/videos.xml?channel_id=" <> ^id} =
             Source.resolve("https://youtube.com/channel/" <> id)

    assert {:ok, "https://bsky.app/profile/news.example/rss"} =
             Source.resolve("https://bsky.app/profile/news.example")

    assert {:error, _} = Source.resolve("file:///etc/hosts")
  end

  test "Atom alternate links and timestamps" do
    xml =
      ~s(<feed xmlns="http://www.w3.org/2005/Atom"><entry><link rel="self" href="/self"/><link href="/watch"/><published>2026-01-02T00:00:00Z</published><title>Episode</title></entry></feed>)

    assert {:ok,
            %{entries: [%{url: "https://example.org/watch", published: ~U[2026-01-02 00:00:00Z]}]}} =
             Source.parse(xml, @url)

    assert {:error, _} = Source.parse("<rss>", @url)
  end

  test "private subscriptions, stable upserts, opt-in Home and cascading unsubscribe" do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(Bonfire.Common.Config.repo())
    {:ok, feed} = Source.parse(@rss, @url)
    {:ok, sub} = Reader.save("a", feed)
    {:ok, _} = Reader.save("b", feed)
    assert [] == Reader.entries("a", home: true)
    assert {0, _} = Reader.set_home("b", sub.id, true)
    assert {1, _} = Reader.set_home("a", sub.id, true)
    {:ok, _} = Reader.save("a", feed)
    assert [%{source: "News"}] = Reader.entries("a", home: true)
    assert [] == Reader.entries("b", home: true)
    assert {0, _} = Reader.unsubscribe("b", sub.id)
    assert {1, _} = Reader.unsubscribe("a", sub.id)
    assert [] == Reader.entries("a")
    assert [_] = Reader.entries("b")
  end

  test "Bluesky descriptions and minute precision dates" do
    xml =
      "<rss><channel><item><description>Update</description><link>/post</link><pubDate>18 Dec 2026 18:27 +0000</pubDate></item></channel></rss>"

    assert {:ok, %{entries: [%{title: "Update", published: ~U[2026-12-18 18:27:00Z]}]}} =
             Source.parse(xml, @url)
  end

  test "Home only merges enabled cards, sorted by time, and leaves other feeds alone" do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(Bonfire.Common.Config.repo())
    {:ok, feed} = Source.parse(@rss, @url)
    {:ok, sub} = Reader.save("a", feed)
    Reader.set_home("a", sub.id, true)
    assert {[], nil} = Bonfire.RSS.Home.mix_page("a", [], %{feed_name: :local}, [])

    assert {[], nil} =
             Bonfire.RSS.Home.mix_page(
               "a",
               [],
               %{feed_name: :my, feed_filters: %{sort_by: :likes}},
               []
             )

    assert {[%{entry: article}], nil} = Bonfire.RSS.Home.mix_page("a", [], %{feed_name: :my}, [])

    assert [:new, %{entry: ^article}, :old] =
             Bonfire.RSS.Home.merge(
               [{:new, ~U[2026-01-02 00:00:00Z]}, {:old, ~U[2025-12-31 00:00:00Z]}],
               [article]
             )
  end

  test "same-time articles paginate without repeats" do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(Bonfire.Common.Config.repo())
    {:ok, feed} = Source.parse(@rss, @url)
    [one] = feed.entries
    Reader.save("a", %{feed | entries: [one, %{one | key: "another"}]})
    [first] = Reader.entries("a", limit: 1)
    assert [second] = Reader.entries("a", cursor: {first.published, first.id})
    assert second.id != first.id
  end

  test "one waiting tick queues one job per subscription and stops after removal" do
    repo = Bonfire.Common.Config.repo()
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(repo)
    alias Bonfire.RSS.{Tick, Worker}

    Oban.Testing.with_testing_mode(:manual, fn ->
      {:ok, feed} = Source.parse(@rss, @url)
      {:ok, sub} = Reader.save("owner", feed)
      Tick.schedule()
      Tick.schedule()
      Tick.run_due()
      assert [_] = Oban.Testing.all_enqueued(repo: repo, worker: Tick)

      assert [_] =
               Oban.Testing.all_enqueued(
                 repo: repo,
                 worker: Worker,
                 args: %{subscription_id: sub.id}
               )

      Reader.unsubscribe("owner", sub.id)
      assert Tick.next_tick_at() == nil
    end)
  end

  test "YouTube reports ratings separately from verified likes" do
    xml = """
    <feed><entry><yt:videoId>abcdefghijk</yt:videoId><link href="https://www.youtube.com/watch?v=abcdefghijk"/>
    <media:group><media:community><media:statistics views="321"/><media:starRating count="12"/></media:community></media:group>
    </entry></feed>
    """

    assert {:ok, %{entries: [%{metadata: m}]}} =
             Source.parse(xml, "https://www.youtube.com/feeds/videos.xml")

    assert m["views"] == 321 and m["ratings"] == 12
    assert m["thumb"] == "https://i.ytimg.com/vi/abcdefghijk/hqdefault.jpg"
    refute Map.has_key?(m, "likes")
  end

  test "Bluesky matches interactions to the post URI and handles unavailable data" do
    id = "at://did:plc:abc/app.bsky.feed.post/xyz"

    feed = %{
      url: "https://bsky.app/profile/example.org/rss",
      entries: [%{metadata: %{"id" => id}}]
    }

    assert Bonfire.RSS.Metadata.enrich(feed, fn _, _ -> %{} end) == feed

    out =
      Bonfire.RSS.Metadata.enrich(feed, fn _, _ ->
        %{"posts" => [%{"uri" => id, "likeCount" => 10, "replyCount" => 0, "repostCount" => 3}]}
      end)

    assert [%{metadata: %{"likes" => 10, "replies" => 0, "reposts" => 3}}] = out.entries
  end

  test "search, filter-scoped read status and bookmarks survive refresh and stay private" do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(Bonfire.Common.Config.repo())
    {:ok, feed} = Source.parse(@rss, @url)
    {:ok, sub} = Reader.save("alice", feed)
    Reader.save("bob", feed)
    Reader.save("alice", %{feed | url: @url <> "/other"})
    [one] = Reader.entries("alice", source: sub.id, search: "tWO")
    assert {0, _} = Reader.flag("bob", one.id, :seen, true)
    assert {1, _} = Reader.flag("alice", one.id, :saved, true)
    assert {0, _} = Reader.mark_read("alice", search: "zzzzz")
    assert {1, _} = Reader.mark_read("alice", source: sub.id)
    [entry] = feed.entries
    Reader.save("alice", %{feed | entries: [%{entry | metadata: %{"views" => 31}}]})
    assert [%{seen: true, metadata: %{"views" => 31}}] = Reader.entries("alice", filter: "saved")
    assert %{all: 2, unread: 1, saved: 1} = Reader.counts("alice")
    assert %{unread: 1, saved: 0} = Reader.counts("bob")
    assert {1, _} = Reader.flag("alice", one.id, :seen, false)
    assert [] == Reader.entries("alice", filter: "seen")
  end

  test "platform visibility preserves channel, Home and saved settings per user" do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(Bonfire.Common.Config.repo())
    {:ok, feed} = Source.parse(@rss, "https://www.youtube.com/feeds/videos.xml?channel_id=A")
    {:ok, a} = Reader.save("me", feed)
    {:ok, b} = Reader.save("me", %{feed | url: feed.url <> "B"})
    Reader.save("other", feed)
    Reader.set_home("me", a.id, true)
    [row] = Reader.entries("me", home: true)
    Reader.flag("me", row.id, :saved, true)
    Reader.set_visible("me", b.id, false)
    assert {0, _} = Reader.set_visible("other", a.id, false)
    Reader.set_platform("me", "youtube", false)
    assert [] == Reader.entries("me", home: true)
    assert %{all: 0} = Reader.counts("me")
    assert [_] = Reader.entries("other")
    assert ["youtube"] == Reader.hidden_platforms("me")
    Reader.save("me", %{feed | url: feed.url <> "C"})
    assert [] == Reader.entries("me")
    Reader.set_platform("me", "youtube", true)
    assert [%{saved: true}] = Reader.entries("me", home: true)
    assert [] == Reader.entries("me", source: b.id)
    assert %{all: 2} = Reader.counts("me")
  end
end
