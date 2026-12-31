defmodule LocalSetup do
  use Phoenix.Controller, formats: [:html]
  import Plug.Conn
  @redirect_uri "http://127.0.0.1:4100/bonfire_rss/accounts/youtube/callback"
  def show(conn, _), do: page(conn, "")

  def save(conn, %{"google" => %Plug.Upload{path: path}}) do
    with {:ok, data} <- File.read(path),
         {:ok,
          %{"web" => %{"client_id" => id, "client_secret" => secret, "redirect_uris" => uris}}}
         when is_list(uris) and is_binary(id) and is_binary(secret) <- Jason.decode(data),
         true <-
           @redirect_uri in uris and String.ends_with?(id, ".apps.googleusercontent.com") and
             secret != "" do
      System.put_env("BONFIRE_RSS_YOUTUBE_CLIENT_ID", id)
      System.put_env("BONFIRE_RSS_YOUTUBE_CLIENT_SECRET", secret)
      redirect(conn, to: "/bonfire_rss/connect")
    else
      _ -> page(conn, "請檢查是否為網頁應用程式 JSON，且包含下方完整回呼網址。")
    end
  end

  def save(conn, %{"vimeo" => token}) when is_binary(token) and byte_size(token) in 10..512 do
    System.put_env("BONFIRE_RSS_VIMEO_TOKEN", String.trim(token))
    page(conn, "已載入 Vimeo 權杖。請到新增訂閱貼上頻道網址。")
  end

  def save(conn, _), do: page(conn, "請選擇有效的 JSON 或輸入 Vimeo 公開權杖。")

  defp page(conn, notice) do
    csrf = Plug.CSRFProtection.get_csrf_token()
    installed = not is_nil(Bonfire.RSS.Accounts.provider("youtube"))
    ready = Bonfire.RSS.Accounts.config("youtube") != nil

    conn
    |> put_resp_header("cache-control", "no-store")
    |> put_resp_header("referrer-policy", "no-referrer")
    |> html("""
    <!doctype html><html lang="zh-Hant"><meta charset="utf-8"><title>Bonfire · 連接影片平台</title>
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <style>body{background:#f6f6f8;color:#202026;max-width:710px;margin:6vh auto;padding:0 16px;font:16px/1.7 system-ui}section{padding:24px;background:white;border-radius:20px;margin:20px 0}h2{margin:0}a{color:#0763ae}code{overflow-wrap:anywhere;background:#f1f2f6;padding:6px}button,input{font:inherit;max-width:100%;box-sizing:border-box}button{background:#202026;color:white;border:0;border-radius:30px;padding:9px 18px;cursor:pointer}button:disabled{opacity:.4}form{display:flex;flex-wrap:wrap;gap:12px;align-items:center}p,small{color:#525462}strong{color:#bc451e}input[type=password]{padding:8px;border:1px solid #ccc;border-radius:10px}section{border:1px solid #e3e4eb;box-shadow:0 6px 18px #292f4d06}details{padding:14px 18px;background:#f6f6f9;border-radius:14px;margin-bottom:20px}summary{cursor:pointer;font-weight:600}a{text-decoration:none}input::file-selector-button{border:none;border-radius:9px;padding:10px 14px;margin-right:10px;cursor:pointer}h1{margin-bottom:0}</style>
    <a href="/setup">← 返回連接頁</a><h1>站方設定</h1><p>由管理員設定一次，一般使用者就能直接連接帳號。</p><strong>#{notice}</strong>
    <section #{unless installed, do: "hidden"}><h2>YouTube</h2><p>唯讀授權，匯入你選擇的公開頻道。建議使用一般瀏覽器開啟此頁。</p>
    <p>#{if ready, do: "已啟用 · ", else: "尚未啟用 · "}<a href="/setup">前往連接頁</a></p>
    <details #{unless ready,do: "open"}><summary>Google Cloud 設定步驟</summary>
    <ol><li><a target="_blank" rel="noreferrer" href="https://console.cloud.google.com/projectcreate">建立或選擇 Google Cloud 專案</a>，<a target="_blank" rel="noreferrer" href="https://console.cloud.google.com/apis/library/youtube.googleapis.com">啟用 YouTube Data API v3</a>。</li>
    <li><a target="_blank" rel="noreferrer" href="https://console.cloud.google.com/auth/overview">設定 Google Auth Platform</a>，選 External，於 <a target="_blank" rel="noreferrer" href="https://console.cloud.google.com/auth/audience">Audience</a> 加入自己的測試帳號，於 <a target="_blank" rel="noreferrer" href="https://console.cloud.google.com/auth/scopes">Data Access</a> 加入 youtube.readonly。</li>
    <li><a target="_blank" rel="noreferrer" href="https://console.cloud.google.com/auth/clients/create">建立 OAuth 用戶端</a>，選「網頁應用程式」。已授權的重新導向 URI 請填<br><code>#{@redirect_uri}</code></li>
    <li>下載 JSON 並在下方載入，跳轉後點「使用 Google 登入並匯入」。</li></ol></details>
    <form method="post" enctype="multipart/form-data" action="/setup"><input type="hidden" name="_csrf_token" value="#{csrf}"><input required type="file" name="google" accept=".json"><button>載入 JSON</button></form></section>
    <section><h2>PeerTube</h2><p>免登入。到「新增訂閱」貼上頻道或公開 RSS。</p><code>https://framatube.org/feeds/videos.xml</code></section>
    <section id="vimeo"><h2>Vimeo</h2><p>到 <a target="_blank" rel="noreferrer" href="https://developer.vimeo.com/apps">Vimeo Apps</a> 建立 Unauthenticated 公開讀取權杖，即可訂閱 vimeo.com/channels/staffpicks 等公開頻道。</p>
    <form method="post" action="/setup"><input type="hidden" name="_csrf_token" value="#{csrf}"><input type="password" name="vimeo" required autocomplete="off" placeholder="公開讀取權杖"><button>載入權杖</button></form></section>
    <small>本機單人測試。設定僅供本次服務程序使用，重啟後需重新載入。已匯入的頻道會保存在本機資料庫。</small></html>
    """)
  end
end
