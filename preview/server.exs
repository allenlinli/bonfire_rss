providers =
  for app <- [:bonfire_youtube, :bonfire_x],
      dir = Path.expand("../../#{app}", __DIR__),
      File.exists?(Path.join(dir, "mix.exs")),
      do: {app, [path: dir]}

Mix.install(
  providers ++
    [
      {:bandit, "~> 1.0"},
      {:req_ssrf, "0.2.0"},
      {:tesla, "1.23.0"},
      {:saxy, "~> 1.7"},
      {:floki, "~> 0.38"},
      {:ecto_sql, "~> 3.15"},
      {:postgrex, "~> 0.23"},
      {:oban, "~> 2.24"},
      {:req, "~> 0.7"},
      {:surface, "~> 0.12"}
    ]
)

defmodule Bonfire.Common.Repo do
  use Ecto.Repo, otp_app: :check, adapter: Ecto.Adapters.Postgres
end

defmodule Bonfire.Common.Config do
  def repo, do: Bonfire.Common.Repo
end

{:ok, _} =
  Bonfire.Common.Repo.start_link(url: System.fetch_env!("RSS_PREVIEW_DATABASE_URL"), log: false)

Code.require_file("priv/repo/migrations/20261228000000_create_rss_reader.exs")
Ecto.Migrator.up(Bonfire.Common.Repo, 20_261_228_000_000, Bonfire.RSS.CreateReader)
Code.require_file("priv/repo/migrations/20261228010000_rss_reading_state.exs")
Ecto.Migrator.up(Bonfire.Common.Repo, 20_261_228_010_000, Bonfire.RSS.ReadingState)
Code.require_file("priv/repo/migrations/20261228020000_rss_visibility.exs")
Ecto.Migrator.up(Bonfire.Common.Repo, 20_261_228_020_000, Bonfire.RSS.Visibility)

defmodule TestObanMigration do
  use Ecto.Migration
  def up, do: Oban.Migration.up()
end

Ecto.Migrator.up(Bonfire.Common.Repo, 20_261_228_000_001, TestObanMigration)

{:ok, _} =
  Oban.start_link(
    repo: Bonfire.Common.Repo,
    queues: [import: 3, scheduled: 1],
    plugins: [],
    peer: false,
    notifier: Oban.Notifiers.Isolated
  )

Code.require_file("#{System.fetch_env!("BONFIRE_COMMON_PATH")}/lib/oban_tick.ex")

defmodule ProcessTree do
  def get(key), do: Process.get(key)
end

defmodule Untangle do
  def warn(_, _), do: nil
end

Code.require_file("#{System.fetch_env!("BONFIRE_COMMON_PATH")}/lib/http/ssrf.ex")

for file <-
      ~w(lib/reader/accounts.ex lib/reader/metadata.ex lib/reader/providers/vimeo.ex lib/reader/providers/loops.ex lib/reader/source.ex lib/reader/reader.ex lib/reader/worker.ex lib/reader/home.ex),
    do: Code.require_file(file)

defmodule LivePlugs do
  def on_mount(_, _, _, socket), do: {:cont, socket}
end

defmodule Bonfire.UI.Common.Web do
  defmacro __using__(:controller) do
    quote do
      use Phoenix.Controller, formats: [:html]
      import Plug.Conn
      defp current_user(_), do: %{id: "a"}
    end
  end

  defmacro __using__(type) do
    base = if type == :surface_live_view, do: Surface.LiveView, else: Surface.Component

    quote do
      use unquote(base)
      import Phoenix.Component, only: [form: 1, assign: 2, assign: 3]
      import Bonfire.UI.Common.Web
    end
  end

  defmacro declare_extension(_, _), do: nil
  defmacro declare_nav_link(_, _), do: nil
  def current_user_id(_), do: "a"

  def l(text),
    do:
      Map.get(
        %{
          "RSS" => "RSS 動態牆",
          "Follow a website, feed, YouTube channel or Bluesky profile. Your subscriptions are private." =>
            "輸入網站、RSS、YouTube 頻道或 Bluesky 個人頁網址。只有你看得到訂閱清單。",
          "Website or feed URL" => "網站或訂閱網址",
          "Checking…" => "讀取中…",
          "Follow" => "訂閱",
          "Subscriptions" => "管理訂閱",
          "Hide from Home" => "從首頁隱藏",
          "Show in Home" => "加入首頁",
          "Unfollow" => "取消訂閱",
          "Older articles" => "較早的文章",
          "No articles yet." => "還沒有文章",
          "Unfollow and remove saved articles?" => "取消訂閱並刪除文章？",
          "Could not read a feed. Try a direct RSS or Atom URL." => "無法讀取，請試試直接輸入 RSS 或 Atom 網址。"
        },
        text,
        text
      )
end

Code.require_file("lib/web/views/accounts_controller.ex")
Code.require_file("lib/web/components/icons.ex")
Code.require_file("lib/web/views/connections.ex")
Code.require_file("lib/web/components/card_live.ex")
Code.require_file("lib/web/views/home_live.ex")
Application.put_env(:bonfire_ui_social, :home_mixer, Bonfire.RSS.Home)
Application.put_env(:bonfire_common, :ssrf, resolver: &Bonfire.Common.HTTP.SSRF.resolve/3)

defmodule DemoHome do
  use Surface.LiveView
  data(rows, :list)

  def mount(_, _, socket) do
    articles = Bonfire.RSS.Reader.entries("a", home: true)

    base =
      case articles do
        [a | _] -> a.published
        _ -> DateTime.utc_now()
      end

    posts = [
      {%{user: "Mina", note: "週末來交換大家最近在讀的部落格吧！"}, DateTime.add(base, 60)},
      {%{user: "Allen", note: "在 RSS 動態牆打開「管理訂閱」，就可以選哪些來源要出現在這裡。"}, DateTime.add(base, -60)}
    ]

    {:ok, assign(socket, rows: Bonfire.RSS.Home.merge(posts, articles))}
  end

  def render(assigns) do
    ~F"""
    <main><h1>首頁</h1><p>這裡會穿插顯示你選擇的 RSS 來源與範例社群貼文。</p>
    {#for row <- @rows}
      {#case row}
        {#match %{entry: entry}}
        <Bonfire.RSS.Web.CardLive entry={entry} />
        {#match post}
        <article class="social"><b>{post.user}</b> · 範例貼文<p>{post.note}</p></article>
      {/case}
    {/for}</main>
    """
  end
end

defmodule Layout do
  use Phoenix.Component

  def root(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang="zh-Hant"><head><title>Bonfire · RSS 預覽</title>
    <link rel="icon" href="data:,"/><meta charset="utf-8"/><meta name="viewport" content="width=device-width,initial-scale=1"/>
    <meta name="csrf-token" content={Plug.CSRFProtection.get_csrf_token()}/>
    <link rel="stylesheet" href="/ui/style.css"/>
    <script src="/phx/phoenix.min.js" defer></script><script src="/lv/phoenix_live_view.min.js" defer></script>
    <script src="/ui/start.js" defer></script></head>
    <body><section><aside><strong><svg width="30" height="34" viewBox="0 0 30 34"><path fill="#ed6336" d="M15 1C21 10 7 10 9 19L4 14C-6 34 26 39 28 20Q29 14 22 8L22 16Q21 5 15 1"/><path fill="#ffce79" d="M16 16Q17 21 12 24C7 32 23 34 21 25Q20 20 16 16"/></svg>Bonfire</strong>
    <nav><a href="/home" class={if @conn.request_path == "/home", do: "active"}><svg viewBox="0 0 24 24"><path d="M3 10L12 3 21 10V21H15V14H9V21H3Z"/></svg>首頁</a>
    <a href="/" class={if @conn.request_path == "/", do: "active"}><svg viewBox="0 0 24 24"><path d="M4 4Q20 4 20 20M4 11Q13 11 13 20"/><circle cx="5" cy="19" r="1"/></svg>RSS 動態牆</a></nav>
    <small>本機預覽</small></aside>
    <div class="content">{@inner_content}</div></section></body></html>
    """
  end
end

System.put_env("BONFIRE_RSS_PUBLIC_URL", "http://127.0.0.1:4100")
Application.put_env(:bonfire_rss, :local_setup, true)

Application.put_env(:phoenix, :filter_parameters, [
  "code",
  "state",
  "selection",
  "ids",
  "google",
  "vimeo",
  "secret",
  "token"
])

Code.require_file("preview/setup.exs")

defmodule Router do
  use Phoenix.Router
  import Phoenix.LiveView.Router

  pipeline :browser do
    plug(:fetch_session)
    plug(:fetch_live_flash)
    plug(:protect_from_forgery)
    plug(:put_root_layout, html: {Layout, :root})
  end

  scope "/" do
    pipe_through(:browser)
    get("/setup", Bonfire.RSS.Web.AccountsController, :index)
    get("/bonfire_rss/connect", Bonfire.RSS.Web.AccountsController, :index)
    get("/setup/admin", LocalSetup, :show)
    post("/setup", LocalSetup, :save)
    post("/bonfire_rss/accounts/:service", Bonfire.RSS.Web.AccountsController, :connect)
    get("/bonfire_rss/accounts/:service/callback", Bonfire.RSS.Web.AccountsController, :callback)
    post("/bonfire_rss/youtube/import", Bonfire.RSS.Web.AccountsController, :import_channels)
    live("/", Bonfire.RSS.Web.HomeLive)
    live("/home", DemoHome)
    live("/bonfire_rss/", Bonfire.RSS.Web.HomeLive)
  end
end

Application.put_env(:check, Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4100],
  url: [host: "127.0.0.1", port: 4100],
  server: true,
  adapter: Bandit.PhoenixAdapter,
  pubsub_server: PreviewPubSub,
  live_view: [signing_salt: Base.encode64(:crypto.strong_rand_bytes(16))],
  secret_key_base: Base.encode64(:crypto.strong_rand_bytes(64))
)

defmodule Endpoint do
  use Phoenix.Endpoint, otp_app: :check

  @session [
    store: :cookie,
    key: "_rss_preview4",
    signing_salt: "preview-rss",
    same_site: "Lax",
    encryption_salt: "rss-local-preview"
  ]
  socket("/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session]])
  plug(Plug.Static, at: "/phx", from: :phoenix)
  plug(Plug.Static, at: "/lv", from: :phoenix_live_view)
  plug(Plug.Static, at: "/ui", from: Path.expand("ui", __DIR__), only: ~w(style.css start.js))
  plug(:local_only)
  defp local_only(%{host: "127.0.0.1", remote_ip: {127, 0, 0, 1}} = conn, _), do: conn
  defp local_only(conn, _), do: conn |> Plug.Conn.send_resp(403, "Local only") |> Plug.Conn.halt()
  plug(Plug.Parsers, parsers: [:urlencoded, {:multipart, file_length: 64000}], length: 4_000_000)
  plug(Plug.Session, @session)
  plug(Router)
end

{:ok, _} =
  Supervisor.start_link([{Phoenix.PubSub, name: PreviewPubSub}, Endpoint], strategy: :one_for_one)

Process.sleep(:infinity)
