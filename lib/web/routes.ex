defmodule Bonfire.RSS.Web.Routes do
  @behaviour Bonfire.UI.Common.RoutesModule

  defmacro __using__(_) do
    quote do
      scope "/bonfire_rss" do
        pipe_through(:browser)
        pipe_through(:user_required)
        live("/", Bonfire.RSS.Web.HomeLive)
        get("/connect", Bonfire.RSS.Web.AccountsController, :index)
        post("/youtube/import", Bonfire.RSS.Web.AccountsController, :import_channels)
        post("/accounts/:service", Bonfire.RSS.Web.AccountsController, :connect)
        get("/accounts/:service/callback", Bonfire.RSS.Web.AccountsController, :callback)
      end

      if Application.compile_env(:bonfire_rss, :legacy_websub, false) do
        scope "/bonfire_rss/" do
          pipe_through(:basic_json)
          get("/webhook", Bonfire.RSS.PubSubHubbub.WebhookController, :callback)
          post("/webhook", Bonfire.RSS.PubSubHubbub.WebhookController, :posted)
        end
      end
    end
  end
end
