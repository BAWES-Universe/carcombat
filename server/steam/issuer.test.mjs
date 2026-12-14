import assert from "node:assert/strict";
import test from "node:test";
import {generateKeyPairSync, randomBytes, createPublicKey, verify} from "node:crypto";
import {once} from "node:events";
import {exchange, settings} from "./issuer.mjs";

const plan = {issuer: "https://accounts.example.test", app_id: 1001, database: "staging"};
const audience = "jh:1001:staging";

function credentials() {
    return {
        publisher: randomBytes(16).toString("hex"),
        salt: randomBytes(32).toString("hex"),
        signing: generateKeyPairSync("ec", {namedCurve: "prime256v1"}).privateKey.export(
            {type: "pkcs8", format: "pem"})
    };
}

test("never issue for Spacewar or an ambiguous origin", () => {
    assert.throws(() => settings({...plan, app_id: 480}));
    for (const issuer of ["http://issuer.test", "https://issuer.test/", "https://a@b.com"]) {
        assert.throws(() => settings({...plan, issuer}));
    }
    assert.throws(() => settings({...plan, database: "'"}));
});

async function fixture(t) {
    const secrets = credentials();
    const id = "76561198000000001";
    const reply = {auth: {result: "OK", steamid: id}, ownsapp: true, calls: []};
    const server = exchange(plan, secrets, async (input, options) => {
        const uri = new URL(input);
        assert.equal(uri.origin, "https://partner.steam-api.com");
        assert.equal(uri.searchParams.get("appid"), "1001");
        assert.equal(uri.searchParams.has("key"), false);
        assert.equal(options.headers["x-webapi-key"], secrets.publisher);
        assert.equal(options.redirect, "error");
        reply.calls.push(uri);
        if (reply.offline) return Response.error();
        if (uri.pathname === "/ISteamUserAuth/AuthenticateUserTicket/v1/") {
            return Response.json({response: {params: reply.auth}});
        }
        assert.equal(uri.pathname, "/ISteamUser/CheckAppOwnership/v4/");
        assert.equal(uri.searchParams.get("steamid"), reply.auth.steamid);
        return Response.json({appownership: {ownsapp: reply.ownsapp}});
    });
    server.listen(0, "127.0.0.1");
    await once(server, "listening");
    t.after(() => server.close());
    const origin = "http://127.0.0.1:" + server.address().port;
    const submit = (ticket, seat = "p1") => fetch(origin + "/steam", {method: "POST",
        headers: {"content-type": "application/json"},
        body: JSON.stringify({ticket, seat, steamid: "00000000000000000"})});
    return {submit, origin, id, reply};
}

const ticket = () => randomBytes(80).toString("hex");

test("one stable pseudonym across logins, isolated P2 and another Steam account", async t => {
    const {submit, origin, id, reply} = await fixture(t);
    const openid = await (await fetch(origin + "/.well-known/openid-configuration")).json();
    assert.equal(openid.issuer, plan.issuer);
    assert.equal(openid.jwks_uri, plan.issuer + "/keys");
    const {keys} = await (await fetch(origin + "/keys")).json();
    assert.equal(keys[0].d, undefined);
    const key = createPublicKey({key: keys[0], format: "jwk"});

    async function login(seat) {
        const response = await submit(ticket(), seat);
        assert.equal(response.status, 200);
        assert.equal(response.headers.get("cache-control"), "no-store");
        assert.equal(reply.calls.at(-2).searchParams.get("identity"), audience + ":" + seat);
        const {token} = await response.json();
        const [header, raw, signature] = token.split(".");
        const h = JSON.parse(Buffer.from(header, "base64url"));
        assert.equal(h.kid, keys[0].kid);
        assert.equal(h.alg, "ES256");
        const claims = JSON.parse(Buffer.from(raw, "base64url"));
        assert.equal(claims.iss, plan.issuer);
        assert.equal(claims.aud, audience);
        assert.equal(claims.exp - claims.iat, 900);
        assert.ok(!JSON.stringify(claims).includes(id));
        assert.match(claims.sub, new RegExp("^" + seat + ":[0-9a-f]{64}$"));
        assert.ok(verify("sha256", Buffer.from(header + "." + raw),
            {key, dsaEncoding: "ieee-p1363"}, Buffer.from(signature, "base64url")));
        return claims.sub;
    }
    const first = await login("p1");
    assert.equal(await login("p1"), first);
    assert.equal(await login("p2"), "p2:" + first.slice(3));
    reply.auth.steamid = "76561198000000002";
    assert.notEqual(await login("p1"), first);
});

test("bad input, replay, ban, wrong license and verification outage all fail closed", async t => {
    const {submit, reply} = await fixture(t);
    assert.equal((await submit("short")).status, 400);
    assert.equal((await submit(ticket(), "p3")).status, 400);
    assert.equal((await submit("00".repeat(3000))).status, 400);
    assert.equal(reply.calls.length, 0);
    const code = ticket();
    const responses = await Promise.all([submit(code), submit(code)]);
    assert.deepEqual(responses.map(r => r.status).sort(), [200, 409]);
    assert.equal(reply.calls.length, 2);
    reply.auth.publisherbanned = true;
    assert.equal((await submit(ticket())).status, 403);
    reply.auth.publisherbanned = false;
    reply.ownsapp = false;
    assert.equal((await submit(ticket())).status, 403);
    reply.ownsapp = true;
    reply.auth.result = "Fail";
    assert.equal((await submit(ticket())).status, 403);
    reply.offline = true;
    assert.equal((await submit(ticket())).status, 503);
});
