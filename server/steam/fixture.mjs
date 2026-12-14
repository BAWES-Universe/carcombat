// Only used by smoke.sh in its temporary directory. Fresh private key,
// synthetic license and a pre-trusted local SpacetimeDB. No Valve traffic.
import {generateKeyPairSync, randomBytes} from "node:crypto";
import {writeFileSync} from "node:fs";
import {once} from "node:events";
import {exchange} from "./issuer.mjs";

const dest = process.argv[2];
const pair = generateKeyPairSync("ec", {namedCurve: "prime256v1"});
const signing = pair.privateKey.export({type: "pkcs8", format: "pem"});
writeFileSync(dest + "/priv.pem", signing, {mode: 0o600, flag: "wx"});
writeFileSync(dest + "/pub.pem", pair.publicKey.export({type: "spki", format: "pem"}), {flag: "wx"});
const key = {publisher: randomBytes(16).toString("hex"), salt: randomBytes(32).toString("hex"), signing};
const issuer = "https://accounts.example.test";
const valve = async input => input.includes("AuthenticateUserTicket")
    ? Response.json({response: {params: {result: "OK", steamid: "76561198000000001"}}})
    : Response.json({appownership: {ownsapp: true}});

async function issue(name, app_id, database, guest = false) {
    const broker = exchange({issuer, app_id, database}, key, valve);
    broker.listen(0, "127.0.0.1");
    await once(broker, "listening");
    try {
        const res = await fetch("http://127.0.0.1:" + broker.address().port + "/steam", {
            method: "POST", headers: {"content-type": "application/json"},
            body: JSON.stringify({seat: guest ? "p2" : "p1", ticket: randomBytes(80).toString("hex")})
        });
        if (!res.ok) throw new Error("Fixture login failed");
        const {token} = await res.json();
        writeFileSync(dest + "/" + name, token, {mode: 0o600, flag: "wx"});
    } finally {
        broker.close();
    }
}

await issue("p1", 1001, "staging");
await issue("p2", 1001, "staging", true);
await issue("return", 1001, "staging");
await issue("other", 1001, "other");
await issue("other_app", 1002, "staging");
const clock = Date.now;
Date.now = () => clock() - 60 * 60 * 1000;
await issue("expired", 1001, "staging");
