defmodule Bonfire.RSS.Web.Connections do
  use Phoenix.Component
  import Bonfire.RSS.Web.Icons
  @external_resource Path.expand("connections.css", __DIR__)
  @css File.read!(Path.expand("connections.css", __DIR__))
  defp stylesheet, do: Phoenix.HTML.raw(@css)

  def render(assigns) do
    ~H"""
    <!doctype html>
    <html lang="zh-Hant">
    <head>
    <meta charset="utf-8"/><meta name="viewport" content="width=device-width,initial-scale=1"/>
    <title>連接影片平台 · Bonfire</title><style><%= stylesheet() %></style>
    </head>
    <body>
    <nav><div><a href="/bonfire_rss/" class="brand"><svg width="26" height="30" viewBox="0 0 30 34"><path fill="#f45829" d="M15 1C21 10 7 10 9 19L4 14C-6 34 26 39 28 20Q29 14 22 8L22 16Q21 5 15 1"/><path fill="#ffce79" d="M16 16Q19 20 14 24C7 29 20 36 21 25Q20 20 16 16"/></svg>Bonfire</a>
    <a href="/bonfire_rss/" class="back">{icon(:back)} 返回閱讀器</a></div></nav>
    <main>
    <h1>連接影片平台</h1>
    <p>把喜歡的創作者放在一起，隨時切換想看的頻道。</p>
    <p :if={@error} role="alert">{@error}</p>
    <section :if={@installed}>
    <svg class="scene" viewBox="0 0 940 300" preserveAspectRatio="xMaxYMid slice" aria-hidden="true">
    <defs>
    <linearGradient id="sky" x2="0" y2="1"><stop stop-color="#5956a3"/><stop offset=".42" stop-color="#eb8592"/><stop offset=".69" stop-color="#ffbd78"/><stop offset="1" stop-color="#ff9262"/></linearGradient>
    <linearGradient id="veil"><stop stop-color="#171931"/><stop offset=".32" stop-color="#1c1a3b" stop-opacity=".92"/><stop offset=".74" stop-color="#292052" stop-opacity="0"/></linearGradient>
    <linearGradient id="water" x2="0" y2="1"><stop stop-color="#ed8683"/><stop offset="1" stop-color="#605493"/></linearGradient>
    <radialGradient id="halo"><stop stop-color="#ffda7c"/><stop offset="1" stop-color="#ff9b72" stop-opacity="0"/></radialGradient>
    <path id="pine" d="M0 0l-4 13 2-1-5 10 3-1-6 11 4-1-8 13 6-1-9 14 16-2v7h3v-7l15 2-9-14 6 1-8-13 4 1-6-11 3 1-5-10 2 1Z"/>
    </defs>
    <path fill="url(#sky)" d="M0 0h940v300H0z"/>
    <circle cx="708" cy="151" r="170" fill="url(#halo)"/><circle cx="708" cy="151" r="53" fill="#fff2c0"/>
    <path fill="#ffc3ab" opacity=".48" d="M497 78l61-6 73 7-83 2zm254 26 57-6 52 6zm-148 34 44-4 38 4zm124-75 71-6 39 5z"/>
    <path fill="#c46a84" d="M327 179l145-83 68 40 41-8 61 35 42-7 42 20 54-38 38-4 67-41 55 21v105H327z"/>
    <path fill="#895780" d="M420 120l109 20 39 26 31-7 70 25 61 11 66-32 44-8 100-47v115H420z"/>
    <path fill="url(#water)" d="M0 201h940v99H0z"/>
    <path fill="#ffbd92" d="M638 201h123l-62 5 42 3-64 2 56 3-72 3 42-4-16-4 18-4zm32 24 46-3 30 2-49 1zm20 12 33-3 9 2zm-22 10 35-4 42 3z"/>
    <path fill="#483d70" d="M338 104l158 10 40 34 48 28 38 6 41 18 46 5H354zm397 106 57-24 45-27 47-10 56-43v110z"/>
    <path stroke="#452d56" stroke-width="2" fill="none" stroke-linecap="round" d="M602 86q7-1 11 5 2-7 10-8m-36 19q5 0 8 4 2-5 6-6m174-24q4-1 8 4 2-5 7-5"/>
    <g fill="#29274f">
    <path d="M400 159l148 29 61 25 79 17-60 8-228-9zm366 73 69-26 105-50v97z"/>
    <use :for={i <- 0..39} href="#pine" transform={"translate(#{826+i*3} #{201-i-Integer.mod(i*13,27)}) scale(0.48)"}/>
    </g>
    <g fill="#171a34">
    <path d="M0 183l410-12 138 60 93 37 87 32H0zm738 117 99-46 103-44v90z"/>
    <use :for={i <- 0..32} href="#pine" transform={"translate(#{460+i*6} #{149+i*4-Integer.mod(i*17,25)}) scale(#{1.35-i*0.031})"}/>
    <use :for={i <- 0..19} href="#pine" transform={"translate(#{790+i*8} #{256-i*7-Integer.mod(i*19,38)}) scale(#{0.6+i*0.067})"}/>
    </g>
    <path fill="url(#veil)" d="M0 0h940v300H0z"/>
    </svg>
    <div class="intro">
    <strong>{icon(:youtube)} YouTube</strong>
    <h2>把訂閱帶到 Bonfire</h2>
    <p>授權後自動匯入所有頻道，略過已訂閱的項目。<br/>只讀取訂閱清單，不會更改 YouTube 設定。</p>
    <form :if={@ready and not @hidden} action="/bonfire_rss/accounts/youtube" method="post">
    <input type="hidden" name="_csrf_token" value={Plug.CSRFProtection.get_csrf_token()}/>
    <button name="mode" value="auto">使用 Google 登入並匯入</button>
    <button class="choose" name="mode" value="pick">自己挑選頻道</button>
    </form>
    <a :if={not @ready and @local} class="cta" href="/setup/admin">{icon(:gear)} 啟用 YouTube 登入</a>
    <a :if={not @ready and not @local} class="cta" href="/bonfire_rss/?add=1">貼上公開頻道網址</a>
    <a :if={@hidden and @ready} class="cta" href="/bonfire_rss/?manage=1">到管理訂閱開啟 YouTube</a>
    <a :if={not @ready and @local} class="choose" href="/bonfire_rss/?add=1">直接貼上頻道網址</a>
    </div>
    </section>
    <h3>更多影片來源</h3>
    <div class="sources">
    <a :for={{key,name,desc} <- [{:loops,"Loops","追蹤創作者的公開短片"},{:peertube,"PeerTube","用頻道網址或 RSS 訂閱影片"},{:vimeo,"Vimeo","訂閱短片、動畫與影像作品"}]} href={if key==:vimeo and not @vimeo and @local,do: "/setup/admin#vimeo",else: "/bonfire_rss/?add=1&provider="<>to_string(key)}>
    <span class={"tile "<>to_string(key)}>{icon(key)}</span>
    <div><b>{name}</b><small>{desc}</small></div>
    <span class="action">{if key==:vimeo and not @vimeo,do: "尚未啟用",else: "新增"} {icon(:next)}</span>
    </a>
    </div>
    <footer><span>{icon(:seen)} 新訂閱只在閱讀器顯示，可隨時加入首頁。</span><a :if={@local} href="/setup/admin">{icon(:gear)} 站方設定</a></footer>
    </main>
    </body></html>
    """
    |> Phoenix.HTML.Safe.to_iodata()
    |> IO.iodata_to_binary()
  end
end
