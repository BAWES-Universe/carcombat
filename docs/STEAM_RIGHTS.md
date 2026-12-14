# Majlis · Steam content and rights

Every build contains the same cast. That includes Windows, Steam, the Playtest and the offline demo. Local App ID 480 is for private testing only. **Publisher review is still required before distribution.** No build tool can verify an account agreement, permission to use someone's likeness or a license to redistribute source files.

| Material | In the game | Source and review |
| --- | --- | --- |
| Six Garage leads | Six painted portraits and five Arabic lines per driver | OpenAI illustrations and [30 ElevenLabs performances](THE-SIX.md#recording-sheet) |
| 26 Dust Crown rivals | 26 painted portraits and one Arabic signature per rival | OpenAI illustrations and [26 ElevenLabs performances](MAJLIS-RADIO.md) |
| Shared HUD | One 2048 × 1024 sheet of the same 32 illustrations | Review the original art and this derivative together |
| Radio and combat cues | Six synthesized cabin tones, effects and game score | [Asset credits](../assets/CREDITS.md) |
| Store illustrations | Separate, excluded from game builds | [OpenAI backgrounds based on game renders](STEAM_ART.md) |

## Portrait masters

The six Garage and 26 challenger files are lossless WebP at the same 768 × 768 resolution the gallery used in Majlis. Original PNGs are archived at `593a365`. The HUD atlas remains a separate 2048 × 1024 PNG. Steam and portable exports share mipmapped textures with one lossy encode at 0.96 quality. Recheck the changed names and hashes before a public release. **A signature for the Majlis PNG inventory cannot authorize the new inventory.**

For future changes, keep the original illustration in the private rights record. Prepare a lossless 768 × 768 WebP with transparency and retain the authored import preset. Rebuild the HUD atlas with `tools/branding/grid_faces.gd` when changing the lineup or a portrait, then check the result visually. Re-run the media ledger and worksheet steps for the updated cast.

## Review the exact submission

From a clean checkout using Python 3.10 or newer, run these checks in PowerShell. The last command creates a blank private worksheet outside Git. Use a new filename for each review.

```powershell
py -3 -B tools/release/rights.py
py -3 -B tools/release/content_audit_test.py
py -3 -B tools/release/content_audit.py --worksheet "$HOME\Majlis-cast-review.csv"
```

1. In the worksheet, match each of the **89 files** to the account, provider terms, input permissions and generation date. Keep dated evidence in secure private storage. Enter evidence references, scope, decision, reviewer and date. Keep account details, contracts, invoices and access tokens out of Git and out of the shipped files.
2. For **art**, retain the original requests, inputs, outputs and applicable [OpenAI terms](https://openai.com/policies/terms-of-use/). Check for identifiable people, copied characters, trademarks or other third-party rights. Provider terms cannot establish uniqueness or clear third-party rights. Review the separate store art and cutdowns as well.
3. For **audio**, verify the owner's commercial plan was active at generation for every clip. Check each profile, model, attribution, consent and usage restriction under the applicable [ElevenLabs terms and Voice Library addendum](https://elevenlabs.io/terms-of-use). [Commercial guidance](https://help.elevenlabs.io/hc/en-us/articles/13313564601361-Can-I-publish-the-content-I-generate-on-the-platform) excludes Beta Services from the general paid-plan grant. Confirm intended uses including in-game previews, trailers and downloads. Have Kuwaiti speakers check pronunciation and delivery.
4. Check raw-file redistribution separately, including the public source tree, previous releases and historical media. Commercial use in a game does not automatically allow sublicensing raw media or a CC0 dedication. Preserve any earlier valid CC0 grants within their scope. Resolve uncertain rights with the publisher or counsel and replace affected assets where necessary.
5. Verify distribution rights for the contributed code and art. This checkout has no repository-wide code license. Keep the generated notices for Godot and components, GodotSteam, the SpacetimeDB client, Black Ops One under SIL OFL 1.1 and the game credits including the Poly Haven and Kenney CC0 assets. Confirm Steamworks redistribution rights for the Valve runtime and branding.
6. Record the final signed decision, scope, evidence, date, revision and **cast inventory SHA-256** in the private release record. Resolve every pending entry before sign-off. Recheck changed media, permissions, distribution uses or relevant terms. The worksheet cannot authorize a build.

## Build and verify

Only after approval, enter the recorded cast digest in a private PowerShell session. Keep the same session for the [Steam export](STEAM_BUILD.md). Do not derive approval automatically from the current checkout or CI.

```powershell
$env:JH_RIGHTS_REVIEW = "<cast SHA-256 from signed release record>"
py -3 -B tools/release/content_audit.py --public
```

All partner App IDs require an exact match. The digest identifies the reviewed assets and is public information. It cannot prove ownership. Leave `JH_STEAM_CAST` unset. A stale `field` value stops packaging. The legacy Windows `--field` switch now warns and builds the same full cast. Windows packages and GitHub drafts still need the publisher's review before public release. Close the session when finished.

Keep Steam's `build.json` with the review. Expect `cast` to be `studio`, `rights_inventory` to match the 89-file cast review and `media_review` to match the larger [media ledger](../steam/media.csv). Launch the exact package. Check driver selection, rival portraits and callouts, English captions, the **Voices** and **Captions** switches and the shipped `NOTICES.txt`. Recapture [store footage](STEAM_STORE.md) from the approved build, including the updated HUD.

The [audit](../tools/release/content_audit.py) checks the complete cast file set, credit files, source and staging digests, duplicate bytes and texture presets. After Godot export it checks each resource path and imported payload in the PCK against the clean import, including all six cabin tones. It cannot identify edited or transcoded copies. Revisit the validator before changing the pack format.

The ledger tracks source, terms, use and SHA-256. Run `python tools/release/rights.py` before packaging. For deliberate changes verify provenance, update the [credits](../assets/CREDITS.md), then run `python tools/release/rights.py --record` and review each changed row. Never auto-update the ledger in CI.

## Valve Content Survey

Review Valve's [current survey](https://partner.steamgames.com/doc/gettingstarted/contentsurvey) for each submitted product, including vehicle combat and story violence. Report **pre-generated AI content**. Adapt this draft to the exact shipped build and promotional material.

> We used OpenAI image generation for the portraits of 32 fictional drivers and for Steam store illustrations based on our game artwork. The HUD reuses those portraits. We used ElevenLabs voice profiles for 56 prerecorded Arabic lines. AI tools also assisted with writing biographies, dialogue and English captions, programming and creating tools for game art and environments. The game uses authored combat logic for computer-controlled drivers. No generative AI creates content during play.
