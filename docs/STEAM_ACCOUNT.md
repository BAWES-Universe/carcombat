# Steam accounts and online careers

The game asks Steam for proof **on entering online play**. A short service exchanges this proof for a signed SpacetimeDB login. The official client waits for the server to confirm it before listing rooms. Failure offers retry or offline play. A missing policy, bad account, stale module or unavailable verifier never silently gives this player a new guest career.

| Channel | Identity and progression |
|---|---|
| Spacewar 480 / portable | Development and portable servers keep the original SpacetimeDB identity. No linking, production ticket exchange or publishing under 480. |
| Demo | Offline sampler. No verifier. |
| Playtest | Own app, HTTPS issuer, salt and locked `junkyard-heat-playtest` database. |
| Early Access | Own app, HTTPS issuer, salt and locked `junkyard-heat-steam` database. Keep `junkyard-heat` for existing portable players. |

Official sign-in requires a Steam export and its exact packaged host and database. Custom servers use the guest path. They never receive the game's Steam Web API ticket. Room codes and names convey no account authority.

## What follows the account

1. GodotSteam issues a fresh [Web API ticket](https://partner.steamgames.com/doc/api/ISteamUser#GetAuthTicketForWebApi) scoped to `jh:<app>:<database>:<seat>`. The client checks the active app, user and callback handle, posts the ticket over HTTPS without redirects, then cancels it. The issuer checks [ticket validity](https://partner.steamgames.com/doc/webapi/ISteamUserAuth#AuthenticateUserTicket), reported bans and [current access](https://partner.steamgames.com/doc/webapi/ISteamUser#CheckAppOwnership). A family license credits the player using it.
2. The issuer signs a 15-minute ES256 token with audience `jh:<app>:<database>` and subject `p1:<digest>` or `p2:<digest>`. The digest is HMAC-SHA256 of the audience and active SteamID64 with a private per-channel salt. [SpacetimeDB](https://spacetimedb.com/docs/core-concepts/authentication/) verifies signature and expiry on login. Rust checks issuer, exact audience, seat and sender. The client keeps the bearer in memory. The SDK can request a fresh exchange on reconnect near expiry. Active sockets are **not** evicted when the token expires or ownership changes.
3. SpacetimeDB derives the profile key from issuer and subject, so a new machine sees the existing server Player and Unlock rows. The Garage shows verified online level and XP. The second local controller has a separate, persistent guest profile under that Steam account. P2 needs P1 present to enter the same room and cannot host independently. One simultaneous socket per signed seat. No name-based linking, guest migration or Playtest transfer.
4. The server settles signed careers for participants still active in the room after at least 30 seconds of live play, capped at 15 XP per eligible second. [Driver Pass and Steam stats](STEAM_PROGRESS.md) retain separate local / Cloud data. Client-reported movement and hits and private-room farming still limit competitive trust. Keep all of these out of cash rewards and ranked qualification.

## Owner setup per online channel

Keep the broker, its plan, credentials and logs outside the game distribution. These steps require actual publisher access. The test fixture uses no publisher credentials.

1. Set the App ID, depot, database and a dedicated lowercase HTTPS origin without path or trailing slash in [apps.json](../steam/apps.json). Export the same public plan used for the build. With Bash and a private directory already created, for example

   ```sh
   umask 077
   python3 -B tools/release/steam.py --channel playtest --plan-json > /secure/plan.json
   openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out /secure/account-key.pem
   openssl rand -hex 32 > /secure/subject-salt
   ```

   Generate the key and salt **once**. Back them up encrypted. Changing the salt, issuer, App ID or database changes profile keys. To rotate only the signing key, serve the next public key in `JH_ROLLOVER_PUBLIC_KEY` (PEM file path) alongside the active one. Confirm its propagation in Maincloud before swapping. Keep the old public key available until issued tokens and caches expire.

2. Run Node 24 with `node server/steam/issuer.mjs /secure/plan.json`. Supply the [publisher key](https://partner.steamgames.com/doc/webapi_overview/auth) for this app via secret manager as `JH_PUBLISHER_KEY`, the trimmed 64 hex characters as `JH_SUBJECT_SALT` and the private PEM path as `JH_SIGNING_KEY`. No database credential belongs here. Put TLS in front of loopback port 8059 (or `PORT`). Forward only public GETs to `/.well-known/openid-configuration` and `/keys`, and an uncached POST to `/steam` with JSON and Content-Length up to 6144 bytes.
3. **Before enabling the gate**, verify discovery and JWKS externally. Maincloud discovers and caches the public ES256 key from those URLs. The owner must confirm a real signed connection on a private staging instance before trusting the issuer in production. Never upload a private signing key to the database. Local smoke uses a pre-trusted key and does not prove this step.
4. Publish the matching [module](STEAM_PUBLIC.md) to the dedicated database using `--delete-data=never`. Drain before changing access. Sign in to the SpacetimeDB CLI as its owner. Run the following on the operator machine, using the same public plan. Review the generated statement **before** executing SQL.

   ```sh
   statement=$(node server/steam/issuer.mjs /secure/plan.json --policy)
   echo "$statement"
   ```

   Check issuer, audience and especially the operator against `spacetime login show`. Use the same owner identity to insert the row once. This operator must retain SQL access for recovery. Example for Playtest

   ```sh
   spacetime sql junkyard-heat-playtest -s https://maincloud.spacetimedb.com "$statement"
   spacetime sql junkyard-heat-playtest -s https://maincloud.spacetimedb.com 'SELECT * FROM steam_gate'
   ```

   The three new tables are private. Only owner SQL configures the gate. The operator bypasses the connection check for administration without receiving a verified career. If rollback is needed, close public access first, drain and use that same account to `DELETE FROM steam_gate WHERE id = 1`. No row restores legacy guest admission and causes signed game confirmation to fail. Never leave a public Steam database in that state. A mixed gate with `locked = false` also admits unverified guests.
5. On staging, test two licensed accounts, second controller, denial for a revoked license, account switch, expiry and reconnect, duplicate seat rejection, then a fresh install recovering earned XP. Confirm wrong app, wrong database and guest sessions fail. Perform the same checks on each release channel before distributing keys.

## Limits and privacy

The single worker admits a burst of 24 exchanges, 12/s sustained, 24 in flight. A success costs two Valve calls per seat. It reserves ticket hashes for 75 minutes in memory (65,536 maximum). A retry needs a fresh ticket. Add per-source edge quotas and verify the partner API budget before opening invitations. Restarts lose the replay cache. Use shared replay reservations and rate limits before running multiple workers. Monitor status counts and latency only. Disable logging of bodies, auth headers, URL queries and upstream request details, including in your proxy and tracing tools.

SteamID64 is handled transiently for the exchange and never copied into token claims. Player names, pseudonymous IDs and game results can still be public in game tables. A private participation row records each verified seat’s room and entry time. Settlement clears it. An abandoned lobby can keep one row per profile until its next join. Document retention, access and deletion for these records before launch. Protect DNS and the private issuer as account infrastructure.

## Reproduce locally

From the repo root after the normal Godot import and WASM release build, with Node 24 and the project's SpacetimeDB CLI on PATH

```sh
node --test server/steam/issuer.test.mjs
godot --headless -s tools/steam_account_test.gd
bash server/steam/smoke.sh
```

Set `GODOT` or `SMOKE_WASM` for custom paths. The Bash test runs a temporary database on loopback port 31582, synthetic Valve responses, signed tokens and real Godot SDK connections. Before setup, expect the client confirmation reducer to refuse the account (HTTP 530 and `Steam account required`). With the gate active, expect guest and wrong app/database rejection (403), expiry (401) and P1/P2 success (200). The test then pairs two seats, settles a timed match and verifies XP after a fresh login. No live accounts, Maincloud or production secrets are used.
