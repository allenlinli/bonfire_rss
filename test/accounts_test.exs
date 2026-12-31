defmodule Bonfire.RSS.AccountsTest do
  use ExUnit.Case, async: true
  @moduletag :backend
  alias Bonfire.RSS.Accounts
  @config %{id: "example", secret: "example", callback: "https://example.org/return"}

  if is_nil(Bonfire.RSS.Accounts.provider("youtube")),
    do: @tag(skip: "optional youtube connector not installed")

  test "authorization is tied to owner, platform, random state and expiry before any requests" do
    {url, pending} = Accounts.begin_auth("youtube", "owner", @config)
    opts = URI.decode_query(URI.parse(url).query)
    assert opts["code_challenge_method"] == "S256"
    refute String.contains?(url, pending.verifier)
    reject = fn _, _ -> flunk("unexpected network call") end
    params = %{"state" => pending.state, "code" => "test-code"}

    for {provider, user, session} <- [
          {"x", "owner", pending},
          {"youtube", "guest", pending},
          {"youtube", "owner", %{pending | expires: 0}},
          {"youtube", "owner", %{pending | state: "invalid"}}
        ] do
      assert {:error, :authorization} =
               Accounts.finish(provider, user, @config, session, params, reject)
    end
  end

  if is_nil(Bonfire.RSS.Accounts.provider("youtube")),
    do: @tag(skip: "optional youtube connector not installed")

  test "YouTube reads paginated channel choices without auto-subscribing" do
    {_, pending} = Accounts.begin_auth("youtube", "owner", @config)

    request = fn
      "https://oauth2.googleapis.com/token", opts ->
        assert opts[:form][:code_verifier] == pending.verifier
        {:ok, %{"access_token" => "fixture"}}

      "https://www.googleapis.com/youtube/v3/subscriptions", opts ->
        assert opts[:params][:mine]

        if opts[:params][:pageToken] do
          {:ok,
           %{
             "items" => [
               %{
                 "snippet" => %{
                   "title" => "Local",
                   "resourceId" => %{"channelId" => "UCabcdefghijklmnopqrstuv"}
                 }
               }
             ]
           }}
        else
          {:ok, %{"items" => [], "nextPageToken" => "next"}}
        end
    end

    assert {:ok, [%{title: "Local"}], false} =
             Accounts.finish(
               "youtube",
               "owner",
               @config,
               pending,
               %{"state" => pending.state, "code" => "test"},
               request
             )
  end

  if is_nil(Bonfire.RSS.Accounts.provider("x")),
    do: @tag(skip: "optional x connector not installed")

  test "X gets the signed-in user's latest posts, with author and original link" do
    {_, pending} = Accounts.begin_auth("x", "owner", @config)

    request = fn
      "https://api.x.com/2/oauth2/token", _ ->
        {:ok, %{"access_token" => "fixture"}}

      "https://api.x.com/2/users/me", _ ->
        {:ok, %{"data" => %{"id" => "123"}}}

      "https://api.x.com/2/users/123/timelines/reverse_chronological", opts ->
        assert opts[:params][:max_results] == 10

        {:ok,
         %{
           "data" => [
             %{
               "id" => "42",
               "text" => "hello",
               "created_at" => "2026-01-01",
               "author_id" => "456"
             }
           ],
           "includes" => %{
             "users" => [%{"id" => "456", "name" => "Example", "username" => "example"}]
           }
         }}
    end

    assert {:ok, [%{text: "hello", url: "https://x.com/example/status/42"}], false} =
             Accounts.finish(
               "x",
               "owner",
               @config,
               pending,
               %{"state" => pending.state, "code" => "test"},
               request
             )
  end
end
