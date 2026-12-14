// Steam ticket exchange for the SpacetimeDB OIDC handshake. Bind only to
// loopback behind TLS. No client SDK, database credentials or user database.
import { execFileSync } from "node:child_process";
import { createHash, createHmac, createPrivateKey, createPublicKey, sign } from "node:crypto";
import { readFileSync } from "node:fs";
import { createServer } from "node:http";
import { pathToFileURL } from "node:url";

const digest = (s) => createHash("sha256").update(s).digest("hex");
const encode = (o) => Buffer.from(JSON.stringify(o)).toString("base64url");

export function settings({issuer, app_id: app, database}) {
    if (!Number.isInteger(app) || app === 480 || app < 1 || app > 0xffffffff ||
        typeof issuer !== "string" || issuer.length > 128 ||
        !/^https:\/\/(?:[a-z0-9-]+\.)+[a-z]{2,63}$/.test(issuer) ||
        new URL(issuer).origin !== issuer || typeof database !== "string" ||
        !/^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(database) || database.length > 64) {
        throw new Error("Use the validated build plan for an owned app.");
    }
    const aud = `jh:${app}:${database}`;
    return {issuer, app, aud};
}

function publicKey(key) {
    const jwk = createPublicKey(key).export({format: "jwk"});
    if (jwk.crv !== "P-256") throw new Error("Use a P-256 signing key.");
    return {...jwk, use: "sig", alg: "ES256", kid: digest(jwk.x + "." + jwk.y).slice(0, 32)};
}

function mint({issuer, aud}, key, kid, sub) {
    const iat = Math.floor(Date.now() / 1000);
    // The SDK requests another exchange on reconnect near token expiry.
    const input = encode({typ: "JWT", alg: "ES256", kid}) + "." +
        encode({iss: issuer, aud, sub, iat, exp: iat + 15 * 60});
    const signature = sign("sha256", Buffer.from(input), {key, dsaEncoding: "ieee-p1363"});
    return input + "." + signature.toString("base64url");
}

async function steamUser(fetcher, publisher, {app, aud}, ticket, seat) {
    async function api(method, args) {
        const params = new URLSearchParams({appid: String(app), ...args});
        const res = await fetcher("https://partner.steam-api.com/" + method + "/?" + params, {
            headers: {"x-webapi-key": publisher},
            signal: AbortSignal.timeout(3500),
            redirect: "error"
        });
        if (!res.ok) throw new Error("Steam verification unavailable");
        return res.json();
    }
    const auth = await api("ISteamUserAuth/AuthenticateUserTicket/v1",
        {ticket, identity: aud + ":" + seat});
    const p = auth?.response?.params;
    // Keep SteamID64 as decimal text at all times. The active player gets
    // the career, even when their license comes from a family account.
    if (p?.result !== "OK" || typeof p.steamid !== "string" ||
        !/^[1-9][0-9]{16}$/.test(p.steamid) || p.publisherbanned || p.vacbanned) return null;
    const license = await api("ISteamUser/CheckAppOwnership/v4", {steamid: p.steamid});
    return license?.appownership?.ownsapp === true ? p.steamid : null;
}

export function exchange(plan, secrets, fetcher = fetch) {
    const config = settings(plan);
    const {publisher, salt, signing, rollover} = secrets;
    if (!publisher || !/^[a-f\d]{64}$/i.test(salt)) throw new Error("Missing service credentials");
    const key = createPrivateKey(signing);
    const keys = [publicKey(key)];
    if (rollover) keys.push(publicKey(rollover));
    const seen = new Map();
    let inflight = 0;
    let budget = 24;
    let last = performance.now();
    const server = createServer({maxHeaderSize: 8192, requestTimeout: 8000}, async (req, res) => {
        function reply(status, value = {}, published = false) {
            res.writeHead(status, {"content-type": "application/json",
                "cache-control": published ? "public, max-age=60" : "no-store"});
            res.end(JSON.stringify(value));
        }
        if (req.method === "GET" && req.url === "/.well-known/openid-configuration") {
            return reply(200, {issuer: config.issuer, jwks_uri: config.issuer + "/keys",
                id_token_signing_alg_values_supported: ["ES256"]}, true);
        }
        if (req.method === "GET" && req.url === "/keys") return reply(200, {keys}, true);
        if (req.method !== "POST" || req.url !== "/steam") return reply(404);
        const length = Number(req.headers["content-length"]);
        if (req.headers["content-type"] !== "application/json" ||
            !Number.isInteger(length) || length < 1 || length > 6144) return reply(400);
        const now = performance.now();
        budget = Math.min(24, budget + (now - last) * .012);
        last = now;
        if (budget < 1 || inflight >= 24) return reply(429);
        --budget;
        ++inflight;
        try {
            let body = "";
            for await (const chunk of req) body += chunk.toString("utf8");
            let data;
            try { data = JSON.parse(body); } catch { return reply(400); }
            const {ticket, seat} = data ?? {};
            if (typeof ticket !== "string" || !/^(?:[a-f0-9]{2}){16,2560}$/.test(ticket) ||
                (seat !== "p1" && seat !== "p2")) return reply(400);
            // Keep a bounded cache of ticket digests. Reserve before awaiting
            // Valve, so simultaneous submissions cannot both mint sessions.
            for (const [k, until] of seen) {
                if (until > now) break;
                seen.delete(k);
            }
            const fingerprint = digest(ticket);
            if (seen.has(fingerprint)) return reply(409);
            if (seen.size >= 65536) return reply(429);
            seen.set(fingerprint, now + 75 * 60000);
            const user = await steamUser(fetcher, publisher, config, ticket, seat);
            if (!user) return reply(403);
            const stable = createHmac("sha256", Buffer.from(salt, "hex"))
                .update(config.aud + ":" + user).digest("hex");
            reply(200, {token: mint(config, key, keys[0].kid, seat + ":" + stable)});
        } catch {
            // The upstream request includes the ticket. Never log its URL,
            // headers, body or the text of an upstream error.
            reply(503);
        } finally {
            --inflight;
        }
    });
    server.maxConnections = 160;
    server.setTimeout(12000, socket => socket.destroy());
    return server;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
    const plan = JSON.parse(readFileSync(process.argv[2], "utf8").replace(/^\uFEFF/, ""));
    const {issuer, aud} = settings(plan);
    if (process.argv[3] === "--policy") {
        // Emit only DML for review. Never connect to or modify the deployment.
        const caller = execFileSync("spacetime", ["login", "show"], {encoding: "utf8"});
        const owner = caller.match(/c200[0-9a-f]{60}/g);
        if (owner?.length !== 1) throw new Error("Sign in as the database owner first.");
        console.log(`INSERT INTO steam_gate (id, issuer, audience, locked, operator) VALUES (1, '${issuer}', '${aud}', true, 0x${owner[0]})`);
    } else {
        exchange(plan, {
            publisher: process.env.JH_PUBLISHER_KEY,
            salt: process.env.JH_SUBJECT_SALT,
            signing: readFileSync(process.env.JH_SIGNING_KEY),
            rollover: process.env.JH_ROLLOVER_PUBLIC_KEY && readFileSync(process.env.JH_ROLLOVER_PUBLIC_KEY)
        }).listen(Number(process.env.PORT ?? 8059), "127.0.0.1");
    }
}
