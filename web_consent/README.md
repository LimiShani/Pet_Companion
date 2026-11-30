# The consent page

The page an AI client sends the owner to when it connects to WeGotPets
(design and contract: [docs/ai_access.md](../docs/ai_access.md)). It is
one static file: `index.html` with supabase-js from a CDN, plus
`config.js` with the project's URL and publishable key.

What it does: reads `authorization_id` from the URL, signs the owner in
(email and password of their WeGotPets account), shows the client's name and
the four permissions as switches (reading, care, health on; chat off), and
on **Allow** records the connection in WeGotPets (`agent_connect`, with the
chosen scopes) and approves the authorization; **Not now** denies it. Both
end by sending the owner back to the client.

## Setting it up (owner, once)

1. Make `config.js` from `config.example.js` with the project's URL and
   publishable key. `config.js` stays out of git.
2. Host the folder on any static host with HTTPS (Cloudflare Pages or
   GitHub Pages are free). The page must be served at a path, say
   `https://<your host>/oauth/consent/` (so `index.html` is at
   `/oauth/consent/index.html`); keep `config.js` next to it.
3. In the Supabase dashboard, **Authentication → OAuth Server**: enable
   the OAuth 2.1 server, turn on **dynamic client registration** (Claude
   registers itself), and set the **Authorization Path** to
   `/oauth/consent`. In **Authentication → URL Configuration**, the **Site
   URL** must be the host of step 2 (`https://<your host>`): the consent
   URL is Site URL + Authorization Path.
4. Run `supabase/migrations/0039_ai_access.sql` (the page calls
   `agent_connect`), deploy the `mcp` Edge Function, and grant yourself
   `ai.connect` (it is on for the Beta testers group).

Checking it: open `https://<your host>/oauth/consent/` by hand; without an
`authorization_id` it explains that only an assistant can bring you here.
With Claude.ai: Settings → Connectors → Add custom connector →
`https://<project-ref>.supabase.co/functions/v1/mcp`; the browser opens
this page; sign in, Allow; Claude lists the tools.

## Notes

- The page keeps nothing: the session lives in the browser's storage of
  this host, as any supabase-js app, and "Not you?" signs it out.
- The client id comes from `getAuthorizationDetails`'s `client` object
  (`id`, the OAuth client's UUID in supabase-js's types). The database
  finds the connection by the access token's `client_id` claim, so the
  two must be the same value: the first live connection (spike A1 in
  docs/ai_access.md) checks that with a `select auth.jwt() ->> 'client_id'`
  against the `ai_connections` row the page made.
- supabase-js is pinned to an exact version in `index.html`; bump it on
  purpose, not by accident.
