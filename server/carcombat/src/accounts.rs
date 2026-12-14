//! Maincloud verifies the OIDC signature and expiration. The module must
//! also restrict the issuer, the app/database audience and the seat role.
//! A validated subject maps directly to the existing Player and Unlock
//! keys across devices. There is no client-supplied link or XP reducer.
use super::player;
use spacetimedb::{AuthCtx, Identity, ReducerContext, Table, Timestamp};

/// Owner SQL only. No row means the original public service. For a separate
/// Steam deployment insert row 1 before admitting anyone (docs/STEAM_ACCOUNT.md).
#[spacetimedb::table(accessor = steam_gate)]
pub struct SteamGate {
    #[primary_key]
    pub id: u8,
    pub issuer: String,
    pub audience: String,
    pub locked: bool,
    pub operator: Identity,
}

/// One live socket for each verified seat. A client cannot keep two drivers
/// for the same identity by opening another copy of the game.
#[spacetimedb::table(accessor = steam_socket)]
pub struct SteamSocket {
    #[primary_key]
    pub owner: Identity,
}

#[derive(PartialEq, Debug)]
enum Role {
    Portable,
    Driver,
    Guest(Identity),
}

const DENIED: &str = "Steam account required";

fn role(gate: &SteamGate, auth: &AuthCtx, sender: Identity) -> Result<Role, String> {
    if !gate.issuer.starts_with("https://") || gate.audience.is_empty() {
        return Err(DENIED.into());
    }
    let Some(token) = auth.jwt().filter(|t| t.issuer() == gate.issuer) else {
        return if gate.locked {
            Err(DENIED.into())
        } else {
            Ok(Role::Portable)
        };
    };
    // A ticket issued for a different app or channel never falls back to a
    // portable login, even on an intentionally mixed database.
    if token.audience() != std::slice::from_ref(&gate.audience) || token.identity() != sender {
        return Err(DENIED.into());
    }
    let (seat, id) = token.subject().split_once(':').ok_or(DENIED)?;
    if id.len() != 64
        || !id
            .bytes()
            .all(|c| c.is_ascii_hexdigit() && !c.is_ascii_uppercase())
    {
        return Err(DENIED.into());
    }
    match seat {
        "p1" => Ok(Role::Driver),
        "p2" => Ok(Role::Guest(Identity::from_claims(
            &gate.issuer,
            &format!("p1:{id}"),
        ))),
        _ => Err(DENIED.into()),
    }
}

pub(super) fn connect(ctx: &ReducerContext) -> Result<(), String> {
    let Some(gate) = ctx.db.steam_gate().id().find(1) else {
        return Ok(());
    };
    // Owner SQL also enters through client_connected. Allow maintenance
    // without granting a verified career or permission to play.
    if ctx.sender() == gate.operator {
        return Ok(());
    }
    if role(&gate, ctx.sender_auth(), ctx.sender())? != Role::Portable {
        ctx.db
            .steam_socket()
            .try_insert(SteamSocket {
                owner: ctx.sender(),
            })
            .map_err(|_| "Steam seat is already connected")?;
    }
    Ok(())
}

pub(super) fn disconnect(ctx: &ReducerContext) {
    ctx.db.steam_socket().owner().delete(ctx.sender());
}

pub(super) fn admit(ctx: &ReducerContext, room: Option<u64>) -> Result<(), String> {
    let Some(gate) = ctx.db.steam_gate().id().find(1) else {
        return Ok(());
    };
    if let Role::Guest(owner) = role(&gate, ctx.sender_auth(), ctx.sender())? {
        let present = room.is_some()
            && ctx
                .db
                .player()
                .identity()
                .find(owner)
                .is_some_and(|p| p.online && p.current_match == room);
        if !present {
            return Err("P2 needs P1 in the same room".into());
        }
    }
    Ok(())
}

/// One record per verified account. Store original entry time across
/// disconnects. Old rounds cannot credit or detach a newer seat.
#[spacetimedb::table(accessor = steam_participation)]
pub struct SteamParticipation {
    #[primary_key]
    pub owner: Identity,
    pub room: u64,
    pub joined: Timestamp,
}

pub(super) fn seated(ctx: &ReducerContext, room: u64) {
    let owner = ctx.sender();
    if ctx.db.steam_socket().owner().find(owner).is_some() {
        ctx.db.steam_participation().owner().delete(owner);
        ctx.db.steam_participation().insert(SteamParticipation {
            owner,
            room,
            joined: ctx.timestamp,
        });
    }
}

pub(super) fn left(ctx: &ReducerContext, owner: Identity, room: u64) {
    if ctx
        .db
        .steam_participation()
        .owner()
        .find(owner)
        .is_some_and(|r| r.room == room)
    {
        ctx.db.steam_participation().owner().delete(owner);
    }
}

fn bounded_xp(seconds: u64, raw: u64) -> u64 {
    if seconds < 30 {
        0
    } else {
        raw.min(15 * seconds)
    }
}

/// No awards for rapid lobby recycling or leaving before settlement.
/// The server clock sets a hard ceiling on XP even in custom rooms.
/// Locally saved Driver Pass XP is a separate, noncompetitive currency.
pub(super) fn earned(
    ctx: &ReducerContext,
    owner: Identity,
    room: u64,
    live: Timestamp,
    active: bool,
    raw: u64,
) -> u64 {
    let Some(entry) = ctx.db.steam_participation().owner().find(owner) else {
        return if ctx.db.steam_gate().id().find(1).is_some_and(|g| g.locked) {
            0
        } else {
            raw
        };
    };
    if entry.room != room || !active {
        return 0;
    }
    let seconds =
        (super::us(ctx.timestamp) - super::us(live.max(entry.joined))).max(0) as u64 / 1_000_000;
    bounded_xp(seconds, raw)
}

/// The game requires explicit confirmation before presenting a Steam career.
/// In particular, reject a deployment missing the owner's policy row.
#[spacetimedb::reducer]
pub fn confirm_steam(ctx: &ReducerContext) -> Result<(), String> {
    let gate = ctx.db.steam_gate().id().find(1).ok_or(DENIED)?;
    match role(&gate, ctx.sender_auth(), ctx.sender())? {
        Role::Portable => Err(DENIED.into()),
        _ => Ok(()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    const ISS: &str = "https://accounts.example.test";
    const AUD: &str = "jh:101:staging";
    const ID: &str = "f6f23ea3f6f23ea3f6f23ea3f6f23ea3f6f23ea3f6f23ea3f6f23ea3f6f23ea3";

    fn gate(locked: bool) -> SteamGate {
        SteamGate {
            id: 1,
            issuer: ISS.into(),
            audience: AUD.into(),
            locked,
            operator: Identity::ZERO,
        }
    }

    fn login(issuer: &str, aud: &str, user: &str, locked: bool) -> Result<Role, String> {
        let auth = AuthCtx::from_jwt_payload(format!(
            r#"{{"iss":"{issuer}","aud":"{aud}","sub":"{user}"}}"#
        ));
        role(&gate(locked), &auth, Identity::from_claims(issuer, user))
    }

    #[test]
    fn quick_lobbies_and_implausible_xp_have_a_ceiling() {
        assert_eq!(bounded_xp(10, 600), 0);
        assert_eq!(bounded_xp(29, 100), 0);
        assert_eq!(bounded_xp(30, 100), 100);
        assert_eq!(bounded_xp(60, 9_000), 900);
        assert_eq!(bounded_xp(360, 3_500), 3_500);
    }

    #[test]
    fn driver_and_guest_are_distinct_but_paired() {
        let driver = format!("p1:{ID}");
        let guest = format!("p2:{ID}");
        assert_ne!(
            Identity::from_claims(ISS, &driver),
            Identity::from_claims(ISS, &guest)
        );
        assert_eq!(login(ISS, AUD, &driver, true), Ok(Role::Driver));
        assert_eq!(
            login(ISS, AUD, &guest, true),
            Ok(Role::Guest(Identity::from_claims(ISS, &driver)))
        );
    }

    #[test]
    fn reject_wrong_database_app_or_issuer() {
        let sub = format!("p1:{ID}");
        for audience in ["jh:101:live", "jh:480:staging", ""] {
            assert!(login(ISS, audience, &sub, false).is_err());
        }
        assert!(login("https://other.example", AUD, &sub, true).is_err());
        assert_eq!(
            login("https://other.example", AUD, &sub, false),
            Ok(Role::Portable)
        );
        assert!(login(ISS, AUD, &format!("p3:{ID}"), true).is_err());
        assert!(login(ISS, AUD, "p1:123", true).is_err());
    }
}
