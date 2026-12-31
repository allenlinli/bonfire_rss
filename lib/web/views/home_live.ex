defmodule Bonfire.RSS.Web.HomeLive do
  use Bonfire.UI.Common.Web, :surface_live_view
  alias Bonfire.RSS.Reader

  declare_extension(l("RSS"),
    icon: "ph:rss-fill",
    description: l("Read external feeds privately"),
    default_nav: [Bonfire.RSS.Web.HomeLive]
  )

  declare_nav_link(l("RSS"), page: "rss_reader", href: "/bonfire_rss", icon: "ph:rss-fill")
  on_mount({LivePlugs, [Bonfire.UI.Me.LivePlugs.LoadCurrentUser]})

  data(form, :any)
  data(example, :string)
  data(sources, :list)
  data(articles, :list)
  data(more, :boolean)
  data(busy, :boolean)
  data(home_available, :boolean)
  data(problem, :string)
  import Bonfire.RSS.Web.Icons
  data(filter, :string)
  data(selected, :any)
  data(search, :string)
  data(panel, :string)
  data(counts, :map)
  data(limit, :integer)
  data(search_form, :any)
  data(hidden, :list)
  data(accounts, :list)
  data(groups, :list)
  data(reader_mode, :string)
  data(slide, :integer)
  data(featured, :list)
  @size 30
  @external_resource Path.expand("reader.css", __DIR__)
  @style File.read!(Path.expand("reader.css", __DIR__))
  defp style, do: Phoenix.HTML.raw("<style>" <> @style <> "</style>")

  defp tabs(c),
    do: [
      {"all", :all, "所有文章", c.all},
      {"unread", :unread, "未讀", c.unread},
      {"saved", :saved, "稍後閱讀", c.saved},
      {"seen", :seen, "已讀", c.all - c.unread}
    ]

  defp heading(filter, selected, sources, counts) do
    case Enum.find(sources, &(&1.id == selected)) do
      nil -> elem(List.keyfind(tabs(counts), filter, 0), 2)
      sub -> sub.title
    end
  end

  def mount(params, _session, socket) do
    channel = params["channel"]

    url =
      if is_binary(channel) and Regex.match?(~r/^UC[a-zA-Z0-9_-]{22}$/, channel),
        do: "https://www.youtube.com/channel/" <> channel,
        else: ""

    accounts =
      for {symbol, label} <- [youtube: "YouTube", x: "X"] do
        service = to_string(symbol)
        {symbol, label, service, not is_nil(Bonfire.RSS.Accounts.config(service))}
      end

    socket =
      assign(socket,
        page: "rss_reader",
        accounts: accounts,
        reader_mode: "grid",
        slide: 0,
        filter: "all",
        selected: nil,
        search: "",
        panel:
          cond do
            params["manage"] == "1" -> "manage"
            params["add"] == "1" or url != "" -> "add"
            true -> ""
          end,
        example:
          Map.get(
            %{
              "loops" => "https://loops.video/@loops",
              "peertube" => "https://framatube.org/feeds/videos.xml",
              "vimeo" => "https://vimeo.com/channels/staffpicks"
            },
            params["provider"],
            "https://…"
          ),
        limit: @size,
        search_form: Phoenix.Component.to_form(%{"q" => ""}, as: :search),
        page_title: l("RSS"),
        busy: false,
        problem: nil,
        home_available: Application.get_env(:bonfire_ui_social, :home_mixer) == Bonfire.RSS.Home,
        form: Phoenix.Component.to_form(%{"url" => url}, as: :source)
      )

    {:ok, reload(socket)}
  end

  def handle_event("subscribe", %{"source" => %{"url" => url}}, socket) when is_binary(url) do
    owner = current_user_id(socket)

    if socket.assigns.busy do
      {:noreply, socket}
    else
      {:noreply,
       socket
       |> assign(busy: true, problem: nil)
       |> Phoenix.LiveView.start_async(:subscribe, fn -> Reader.subscribe(owner, url) end)}
    end
  end

  def handle_event("layout", %{"mode" => mode}, socket) when mode in ["grid", "list"],
    do: {:noreply, reload(assign(socket, reader_mode: mode))}

  def handle_event("slide", %{"step" => step}, socket) when step in ["1", "-1"] do
    n = max(length(socket.assigns.featured), 1)

    {:noreply,
     assign(socket, slide: Integer.mod(socket.assigns.slide + String.to_integer(step), n))}
  end

  def handle_event("more", _, socket),
    do: {:noreply, reload(assign(socket, limit: socket.assigns.limit + @size))}

  def handle_event("panel", %{"panel" => p}, socket) when p in ["add", "manage", ""] do
    {:noreply,
     assign(socket, panel: if(socket.assigns.panel == p, do: "", else: p), problem: nil)}
  end

  def handle_event("filter", %{"filter" => f}, socket)
      when f in ["all", "unread", "seen", "saved"] do
    {:noreply, reload(assign(socket, filter: f, selected: nil, limit: @size))}
  end

  def handle_event("source", %{"id" => id}, socket) do
    sub = Enum.find(socket.assigns.sources, &(to_string(&1.id) == id))
    {:noreply, reload(assign(socket, filter: "all", selected: sub && sub.id, limit: @size))}
  end

  def handle_event("platform", %{"name" => name}, socket) do
    if Enum.any?(socket.assigns.groups, fn {key, _, _, _} -> key == name end) do
      Reader.set_platform(current_user_id(socket), name, name in socket.assigns.hidden)
    end

    {:noreply, reload(socket)}
  end

  def handle_event("search", %{"search" => %{"q" => q}}, socket) when is_binary(q) do
    {:noreply, reload(assign(socket, search: String.slice(q, 0, 160), limit: @size))}
  end

  def handle_event("mark", _, socket) do
    Reader.mark_read(current_user_id(socket), options(socket.assigns))
    {:noreply, reload(socket)}
  end

  def handle_event(action, %{"id" => id}, socket) when action in ["open", "seen", "saved"] do
    if row = Enum.find(socket.assigns.articles, &(to_string(&1.id) == id)) do
      {field, value} =
        case action do
          "open" -> {:seen, true}
          "seen" -> {:seen, !row.seen}
          "saved" -> {:saved, !row.saved}
        end

      Reader.flag(current_user_id(socket), row.id, field, value)
    end

    {:noreply, reload(socket)}
  end

  def handle_event(action, %{"id" => id}, socket) when action in ["home", "remove", "visible"] do
    if sub = Enum.find(socket.assigns.sources, &(to_string(&1.id) == id)) do
      owner = current_user_id(socket)

      case action do
        "visible" -> Reader.set_visible(owner, sub.id, !sub.visible)
        "home" -> Reader.set_home(owner, sub.id, !sub.home)
        "remove" -> Reader.unsubscribe(owner, sub.id)
      end
    end

    {:noreply, reload(socket)}
  end

  def handle_async(:subscribe, {:ok, {:ok, _}}, socket),
    do:
      {:noreply,
       reload(
         assign(socket,
           busy: false,
           form: Phoenix.Component.to_form(%{"url" => ""}, as: :source),
           panel: "",
           selected: nil,
           filter: "all",
           search: "",
           limit: @size
         )
       )}

  def handle_async(:subscribe, {:ok, {:error, :vimeo_token}}, socket),
    do: {:noreply, assign(socket, busy: false, problem: "Vimeo 需要管理員設定公開讀取權杖。")}

  def handle_async(:subscribe, _, socket),
    do:
      {:noreply,
       assign(socket,
         busy: false,
         problem: l("Could not read a feed. Try a direct RSS or Atom URL.")
       )}

  defp highlights(rows, %{filter: "all", search: "", selected: nil, reader_mode: "grid"}) do
    rows
    |> Enum.filter(&is_binary(&1.metadata["thumb"]))
    |> Enum.sort_by(&(&1.metadata["views"] || 0), :desc)
    |> Enum.take(5)
  end

  defp highlights(_, _), do: []

  defp options(a), do: [search: a.search, filter: a.filter, source: a.selected]

  defp reload(socket) do
    owner = current_user_id(socket)
    sources = Reader.subscriptions(owner)
    hidden = Reader.hidden_platforms(owner)

    groups =
      for {symbol, label} <- [
            youtube: "YouTube",
            bluesky: "Bluesky",
            loops: "Loops",
            peertube: "PeerTube",
            vimeo: "Vimeo",
            x: "X",
            rss: "RSS"
          ],
          group = Enum.filter(sources, &(&1.platform == to_string(symbol))),
          group != [],
          do: {to_string(symbol), symbol, label, group}

    socket =
      if Enum.any?(
           sources,
           &(&1.id == socket.assigns.selected and &1.visible and &1.platform not in hidden)
         ),
         do: socket,
         else: assign(socket, selected: nil)

    a = socket.assigns
    rows = Reader.entries(owner, [limit: a.limit + 1] ++ options(a))

    featured = highlights(Enum.take(rows, a.limit), a)

    assign(socket,
      featured: featured,
      slide: Integer.mod(a.slide, max(1, length(featured))),
      hidden: hidden,
      groups: groups,
      sources: sources,
      articles: Enum.take(rows, a.limit),
      more: length(rows) > a.limit,
      counts: Reader.counts(owner)
    )
  end
end
