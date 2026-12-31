# Bonfire.RSS

The private reader stores subscriptions, articles, read state and saved items per user. The reader API, refresh jobs and provider integration are separate from the public social importer.

## Video sources

Paste https://loops.video/@loops or another public loops.video profile. The Loops provider loads the latest public page, skips sensitive clips, and shows available thumbnails, likes and comments. Loops and Vimeo are separate provider modules inside the RSS extension.

PeerTube accepts /c/name and /feeds/videos.xml URLs. For Vimeo set BONFIRE_RSS_VIMEO_TOKEN to an unauthenticated public-only app token. Paste https://vimeo.com/channels/staffpicks or a numeric user profile like https://vimeo.com/user12345. Only public videos among the latest 25 are imported. No Vimeo account sync.

Install dependencies and copy the reader migration into the active flavour using the normal Bonfire workflow. Keep the host’s existing pointer migration if prompted. Apply `20261228000000_create_rss_reader.exs`, `20261228010000_rss_reading_state.exs` and `20261228020000_rss_visibility.exs`. On upgrade, apply all pending migrations and allow one refresh to populate metadata for entries still in the source feed.

```sh
just mix deps.get
just mix bonfire.extension.copy_migrations bonfire_rss
just db-migrate
just dev
```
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
