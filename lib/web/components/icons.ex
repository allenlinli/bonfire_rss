defmodule Bonfire.RSS.Web.Icons do
  @moduledoc false
  @icons %{
    loops:
      ~s|<path stroke="#8951ed" stroke-width="3.3" d="M12 12C9 7 8 6 6 6a5 6 0 0 0 0 12C11 18 13 6 18 6a5 6 0 0 1 0 12c-2 0-3-1-4-3"/>|,
    peertube:
      ~s|<g stroke="none"><path fill="#f1680d" d="M4 2v10l9-5z"/><path fill="#888" d="M4 12v10l9-5z"/><path fill="#444" d="M13 7v10l9-5z"/></g>|,
    vimeo:
      ~s|<path fill="#13b9e9" stroke="none" d="M2 9c3-3 6-6 8-4 1.4 1.5 1.5 10 3.5 10 1.2 0 4.2-5.5 3-6.5-.6-.6-1.3-.6-2.6-.1C15.4 4 21 2 22 5.8 23 10 15 21 11 21 7 21 7 9 5 9l-2 1Z"/>|,
    x: ~s|<path d="M3 3h5l13 18h-5ZM21 3l-7.5 8.5M3 21l7.5-8.5"/>|,
    tiles:
      ~s|<rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/>|,
    lines: ~s|<path d="M3 5h2m4 0h12M3 12h2m4 0h12M3 19h2m4 0h12"/>|,
    back: ~s|<path d="m15 5-7 7 7 7"/>|,
    next: ~s|<path d="m9 5 7 7-7 7"/>|,
    trend: ~s|<path d="M2 18 10 10 14 14 22 5M15 5h7v7"/>|,
    shorts:
      ~s|<path d="M15 2a5 5 0 0 1 5 8l-2 1a5 5 0 0 1 0 8l-9 3a5 5 0 0 1-5-8l2-1a5 5 0 0 1 0-8Z" fill="#ff0033" stroke="none"/><path d="m10 8 6 4-6 4Z" fill="white" stroke="none"/>|,
    youtube:
      ~s|<rect x="0" y="3.5" width="24" height="17" rx="5" fill="#ff0033" stroke="none"/><path d="M10 8v8l7-4Z" fill="white" stroke="none"/>|,
    bluesky:
      ~s|<path fill="#1185fe" stroke="none" d="M5 3C8 5 11 9 12 11c1-2 4-6 7-8 2-1.6 4-2 4 1 0 2-.6 6-1 7-.8 2-3 2.5-5.5 2.2 4 1 5.7 3.1 2.6 6.3-3.7 4-5.6.2-7.1-3.3-1.5 3.5-3.4 7.3-7.1 3.3-3.1-3.2-1.4-5.3 2.6-6.3C5 13.5 2.8 13 2 11c-.4-1-1-5-1-7 0-3 2-2.6 4-1Z"/>|,
    rss: ~s|<path d="M4 4Q20 4 20 20M4 11Q13 11 13 20"/><circle cx="5" cy="19" r="1.3"/>|,
    all: ~s|<rect x="3" y="4" width="18" height="16" rx="3"/><path d="M7 8h10M7 12h10M7 16h6"/>|,
    unread:
      ~s|<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="4" fill="currentColor" stroke="none"/>|,
    seen: ~s|<circle cx="12" cy="12" r="9"/><path d="m8 12 3 3 5-6"/>|,
    saved: ~s|<path d="M6 21V5q0-2 2-2h8q2 0 2 2v16l-6-4Z"/>|,
    plus: ~s|<path d="M5 12h14M12 5v14"/>|,
    search: ~s|<circle cx="10" cy="10" r="7"/><path d="m15 15 6 6"/>|,
    check: ~s|<path d="m2 12 5 5L17 6m-5 9 2 2 8-9"/>|,
    gear:
      ~s|<path d="M3 7h4m4 0h10M3 17h10m4 0h4"/><circle cx="9" cy="7" r="2.5"/><circle cx="15" cy="17" r="2.5"/>|,
    views: ~s|<path d="M2 12q10-15 20 0-10 15-20 0Z"/><circle cx="12" cy="12" r="3"/>|,
    likes: ~s|<path d="M12 21 4 13C-2 6 7 0 12 7c5-7 14-1 8 6Z"/>|,
    ratings: ~s|<path d="m12 2 3 6 7 1-5 5 1 7-6-3-6 3 1-7-5-5 7-1Z"/>|,
    replies: ~s|<path d="M21 11a9 8 0 0 1-12 8l-6 2 1-6a9 8 0 1 1 17-4Z"/>|,
    reposts: ~s|<path d="M3 11V8q0-2 2-2h15l-3-3m3 3-3 3m4 4v3q0 2-2 2H4l3 3m-3-3 3-3"/>|,
    play: ~s|<path fill="white" stroke="none" d="M7 4v16l13-8Z"/>|,
    close: ~s|<path d="m6 6 12 12M6 18 18 6"/>|
  }
  def icon(name) do
    Phoenix.HTML.raw(
      ~s|<svg class="rr-icon rr-#{name}" viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.8">#{Map.fetch!(@icons, name)}</svg>|
    )
  end
end
