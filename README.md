# Bonfire.RSS

A private RSS 2.0 and Atom reader for Bonfire Social. Sign in and open `/bonfire_rss`. Paste a feed link, an HTML page advertising an alternate RSS or Atom link, a YouTube channel URL or a Bluesky profile URL. When a page advertises multiple feeds, the first matching link wins. Use a direct URL to choose another.

The reader stores article titles, original links, dates, media statistics and independent read and saved flags per subscription. Opening an article in the reader marks it read. The read button can undo that, including for items saved for later. Search matches title or source. Mark all read affects the entire current filter, including older pages. It never calls the social importer. A subscription starts outside Home. In **Subscriptions**, choose **Show in Home** to mix that source into the chronological Home feed. Refresh Home after changing the setting. Unfollowing deletes the subscription and its saved articles.

## Video view and visibility

The grid shows the five most viewed videos among the loaded visible entries. Search, filters and list view hide the carousel. This ranking does not claim to reproduce any platform's recommendation engine. In Manage subscriptions the platform switches override individual channels without changing their preferences. They affect reader results, counters and chronological Home on reload. Hidden sources still refresh. Unsubscribe to stop polling.

## Independent extensions (v6)

Install the RSS core and either or both of the standalone Mix projects. Add only the desired lines alongside bonfire_rss in config/deps.path, then fetch dependencies and rebuild Bonfire.

```toml
bonfire_youtube = "./optional_extensions/bonfire_youtube"
bonfire_x = "./optional_extensions/bonfire_x"
```

The core supplies authentication, session state, HTTP transport, persistence and the UI. Each optional provider owns its OAuth parameters and remote API calls. YouTube supplies channel conversion and optional Data API statistics. Direct public Atom subscriptions and existing entries remain available without the YouTube app. X needs no YouTube dependency. Each package runs its own mix test. For the standalone preview put the unpacked projects next to bonfire_rss. The preview discovers sibling packages on startup.

## Optional connected views

For deployment use the authenticated Bonfire router. Use a confidential OAuth web client per service. Set `BONFIRE_RSS_PUBLIC_URL` to the instance HTTPS origin without a path. Set these variables only on the server and register the corresponding callback under the same origin.

| Service | Environment | Callback |
| --- | --- | --- |
| YouTube | `BONFIRE_RSS_YOUTUBE_CLIENT_ID`, `BONFIRE_RSS_YOUTUBE_CLIENT_SECRET` | `/bonfire_rss/accounts/youtube/callback` |
| X | `BONFIRE_RSS_X_CLIENT_ID`, `BONFIRE_RSS_X_CLIENT_SECRET`, `BONFIRE_RSS_X_ENABLE_PAID_READS=true` | `/bonfire_rss/accounts/x/callback` |

Keep X disabled until the intended use and display comply with the developer agreement, display requirements and budget. Authorizing X requests a user lookup and up to ten timeline posts. Each authorization is a one-time view, without background sync. No access or refresh token is stored in the database. The YouTube picker lists up to 5,000 channels using youtube.readonly. Start at /bonfire_rss/connect. The primary button imports all on OAuth return. The secondary picker stays valid for 30 minutes. Only new channels are inserted, with Home disabled. Oban imports public feeds in the import queue. Repeat authorization to pick up new subscriptions. Enable YouTube Data API v3 for that client. Use a secure session cookie with SameSite=Lax, filter OAuth code/state parameters in logs, and exclude callback URLs from analytics and proxy request logging. Check provider verification requirements before releasing. Test with real credentials in a staging instance before deployment. Filter selection and ids in server logs as well.

## Video sources

Paste https://loops.video/@loops or another public loops.video profile. The Loops provider loads the latest public page, skips sensitive clips, and shows available thumbnails, likes and comments. Loops and Vimeo are separate provider modules inside the RSS extension.

PeerTube accepts /c/name and /feeds/videos.xml URLs. For Vimeo set BONFIRE_RSS_VIMEO_TOKEN to an unauthenticated public-only app token. Paste https://vimeo.com/channels/staffpicks or a numeric user profile like https://vimeo.com/user12345. Only public videos among the latest 25 are imported. No Vimeo account sync.

## Single-user local preview

Use a dedicated disposable PostgreSQL database. Set RSS_PREVIEW_DATABASE_URL to its Ecto URL and BONFIRE_COMMON_PATH to a local bonfire_common checkout. Run `elixir preview/server.exs` from the extension directory. The preview runs migrations and workers, uses one shared demo identity and binds to loopback only. Do not proxy or expose it. Visit http://127.0.0.1:4100/setup/admin and register http://127.0.0.1:4100/bonfire_rss/accounts/youtube/callback as a Google Web client redirect. Load the JSON locally. Restarting clears in-process credentials but keeps subscriptions. The preview setup routes are excluded from the Bonfire router.

## Local installation

Tested components target bonfire-app `0a0d88f` and bonfire_ui_social `869f10c`. In a Bonfire development checkout with the usual app services and toolchain, put this directory at `extensions/bonfire_rss`. Add this line to `config/deps.path` with local clones enabled.

```toml
bonfire_rss = "./extensions/bonfire_rss"
```

For optional Home integration, use the [social UI with the Home hook](https://github.com/allenlinli/bonfire_ui_social/tree/feat/rss-home) in `extensions/bonfire_ui_social` and set `bonfire_ui_social = "./extensions/bonfire_ui_social"` in the same file.

Install dependencies and copy the reader migration into the active flavour using the normal Bonfire workflow. Keep the host’s existing pointer migration if prompted. Apply `20261228000000_create_rss_reader.exs`, `20261228010000_rss_reading_state.exs` and `20261228020000_rss_visibility.exs`. On upgrade, apply all pending migrations and allow one refresh to populate metadata for entries still in the source feed.

```sh
just mix deps.get
just mix bonfire.extension.copy_migrations bonfire_rss
just db-migrate
just dev
```

Test with a migrated test database using `MIX_ENV=test just mix test extensions/bonfire_rss/test/reader_test.exs` (use `../bonfire_rss/test/reader_test.exs` in the sibling workspace).

## Media and privacy

The reader requests YouTube previews directly from i.ytimg.com with the browser referrer suppressed. This reveals the viewer’s IP address to the image server. Public YouTube Atom statistics supply views and rating counts. To fetch like and comment counts, configure the optional server environment variable `BONFIRE_RSS_YOUTUBE_API_KEY` for YouTube Data API v3. Never embed it in client code. Public Bluesky post URIs are batched to public.api.bsky.app for likes, replies and reposts. Statistics are snapshots. When a refresh yields no new statistics, the last known values remain.

## Operations and limits

- The scheduled and import Oban queues run a tick every 30 minutes while subscriptions exist. If scheduled jobs are cleared, call `Bonfire.RSS.Tick.schedule()` in the running application or add a subscription to restart the chain. Failed fetches leave saved articles intact.
- Each response is limited to 4,000,000 bytes and each fetch accepts up to 200 unique articles. Requests use the Bonfire HTTP guard, including redirects. Only use public feeds. URLs are stored in the database.
- Home mixes at most 100 articles per social page, sorted newest first. Larger batches remain accessible in the independent reader. Newer-page prepends and live notifications do not re-fetch RSS. Reload to see fresh articles.
- Storage and polling are per user and source. There is no automatic retention period or account deletion callback yet. Unsubscribe to purge a source.
- The older public WebSub import route is off by default. It is separate from reader polling and publishes social objects. The compile-time option is `:bonfire_rss, :legacy_websub`.



## Copyright and License

Copyright (c) 2024 Bonfire Contributors

This program is free software: you can redistribute it and/or modify
it under the terms of the GNU Affero General Public License as
published by the Free Software Foundation, either version 3 of the
License, or (at your option) any later version.

This program is distributed in the hope that it will be useful, but
WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
Affero General Public License for more details.

You should have received a copy of the GNU Affero General Public
License along with this program.  If not, see <https://www.gnu.org/licenses/>.
