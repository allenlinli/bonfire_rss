defmodule Bonfire.RSS.Web.AccountsController do
  use Bonfire.UI.Common.Web, :controller
  alias Bonfire.RSS.{Accounts, Reader}

  def index(conn, _) do
    owner = current_user(conn).id

    html(
      private_response(conn),
      Bonfire.RSS.Web.Connections.render(%{
        installed: not is_nil(Accounts.provider("youtube")),
        ready: not is_nil(Accounts.config("youtube")),
        hidden: "youtube" in Reader.hidden_platforms(owner),
        vimeo: System.get_env("BONFIRE_RSS_VIMEO_TOKEN", "") != "",
        local: Application.get_env(:bonfire_rss, :local_setup, false),
        error: Phoenix.Flash.get(conn.assigns.flash, :rss_error)
      })
    )
  end

  def connect(conn, %{"service" => provider} = params) do
    with %{id: owner} when is_binary(owner) <- current_user(conn),
         %{} = config <- Accounts.config(provider),
         false <- provider in Reader.hidden_platforms(owner) do
      {url, pending} = Accounts.begin_auth(provider, owner, config)
      pending = Map.put(pending, :auto, provider == "youtube" and params["mode"] == "auto")
      conn |> private_response() |> put_session(:rss_oauth, pending) |> redirect(external: url)
    else
      _ -> send_resp(conn, 403, "此平台未啟用或已隱藏。")
    end
  end

  def import_channels(conn, params) do
    with %{id: owner} when is_binary(owner) <- current_user(conn),
         false <- "youtube" in Reader.hidden_platforms(owner),
         %{} <- Accounts.config("youtube"),
         signature when is_binary(signature) <- params["selection"],
         {:ok, {^owner, rows}} <-
           Phoenix.Token.verify(conn, "rss-import", signature, max_age: 1800),
         ids when is_list(ids) <- params["ids"] || [],
         selected = MapSet.new(ids),
         chosen = Enum.filter(rows, &(params["all"] == "1" or MapSet.member?(selected, &1.id))),
         {:ok, count} <- Reader.import_youtube(owner, chosen) do
      complete(conn, count, length(chosen), false)
    else
      _ -> send_resp(conn, 400, "匯入已過期或平台已隱藏，請返回閱讀器重新授權。")
    end
  end

  def callback(conn, %{"service" => provider} = params) do
    pending = get_session(conn, :rss_oauth)
    conn = conn |> private_response() |> delete_session(:rss_oauth)

    with %{id: owner} when is_binary(owner) <- current_user(conn),
         %{} = config <- Accounts.config(provider),
         false <- provider in Reader.hidden_platforms(owner),
         {:ok, rows, truncated} <- Accounts.finish(provider, owner, config, pending, params) do
      if provider == "youtube" and pending[:auto] do
        case Reader.import_youtube(owner, rows) do
          {:ok, count} -> complete(conn, count, length(rows), truncated)
          _ -> failed(conn)
        end
      else
        existing = MapSet.new(Reader.subscriptions(owner), & &1.url)
        rows = Enum.uniq_by(rows, &(&1[:id] || &1[:url]))

        html(
          conn,
          Bonfire.RSS.Web.AccountResult.render(%{
            service: provider,
            existing: existing,
            selection:
              if(provider == "youtube", do: Phoenix.Token.sign(conn, "rss-import", {owner, rows})),
            rows: rows,
            truncated: truncated
          })
        )
      end
    else
      _ -> failed(conn)
    end
  end

  defp failed(conn) do
    conn
    |> put_flash(:rss_error, "未完成授權。請重新連接，或直接貼上公開頻道網址。")
    |> redirect(to: "/bonfire_rss/connect")
  end

  defp complete(conn, count, total, truncated) do
    message =
      if total == 0,
        do: "沒有可匯入的新頻道。",
        else: "YouTube · 已新增 #{count} 個頻道，略過 #{total - count} 個已訂閱頻道。影片在背景更新，稍後重新整理即可查看。"

    conn
    |> private_response()
    |> put_flash(:rss_import, message <> if(truncated, do: "本次只讀取前 5,000 個頻道。", else: ""))
    |> redirect(to: "/bonfire_rss/")
  end

  defp private_response(conn) do
    conn
    |> put_resp_header("cache-control", "private, no-store")
    |> put_resp_header("referrer-policy", "no-referrer")
  end
end

defmodule Bonfire.RSS.Web.AccountResult do
  use Phoenix.Component

  def render(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang="zh-Hant">
      <head>
        <meta charset="utf-8"/><meta name="viewport" content="width=device-width, initial-scale=1"/>
        <title>Bonfire · 個人來源</title>
        <style phx-no-curly-interpolation>
          body{color-scheme:light dark;background:Canvas;color:CanvasText;margin:3rem auto;max-width:680px;padding:0 20px;font:16px/1.65 system-ui}
          label{display:flex;align-items:center;gap:12px;padding:13px;border-bottom:1px solid #8883}
          input{width:19px;height:19px;accent-color:#ec592a}small{margin-left:auto}
          footer{position:sticky;bottom:0;background:Canvas;padding:16px 0;display:flex;gap:10px}
          button{font:inherit;border:none;padding:10px 18px;border-radius:24px;cursor:pointer}
          button:first-child{background:#df4920;color:white}
          article{padding:20px 0;border-bottom:1px solid #9995;overflow-wrap:anywhere}
          a{color:LinkText}time{display:block;font-size:13px}p{white-space:pre-wrap}
        </style>
      </head>
      <body>
        <a href="/bonfire_rss/">返回閱讀器</a>
        <h1>{if @service == "x", do: "X · 追蹤動態", else: "YouTube · 我的訂閱"}</h1>
        <p>{if @service == "x", do: "只在這次檢視顯示最近 10 則動態，不儲存到 Bonfire。", else: "只匯入公開影片，保留原有設定。新頻道預設不加入首頁，選擇在 30 分鐘內有效。"}</p>
        <p :if={@truncated}>本次只列出前 5,000 個頻道。</p>
        <p :if={@rows == []}>尚無可顯示的內容。</p>
        <form :if={@service=="youtube" and @rows != []} action="/bonfire_rss/youtube/import" method="post">
          <input type="hidden" name="_csrf_token" value={Plug.CSRFProtection.get_csrf_token()}/>
          <input type="hidden" name="selection" value={@selection}/>
          <h3>共 {length(@rows)} 個頻道</h3>
          <label :for={row <- @rows}>
            <% known = MapSet.member?(@existing,"https://www.youtube.com/feeds/videos.xml?channel_id="<>row.id) %>
            <input type="checkbox" name="ids[]" value={row.id} disabled={known}/>{row.title}
            <small :if={known}>已訂閱</small>
          </label>
          <footer><button type="submit">匯入勾選頻道</button><button type="submit" name="all" value="1">全部匯入</button></footer>
        </form>
        <article :for={row <- @rows} :if={@service=="x"}>
            <strong>{row.title}</strong><time>{row.time}</time><p>{row.text}</p>
            <a href={row.url} target="_blank" rel="noreferrer noopener">在 X 開啟</a>
        </article>
      </body>
    </html>
    """
    |> Phoenix.HTML.Safe.to_iodata()
    |> IO.iodata_to_binary()
  end
end
