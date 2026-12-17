# Junkyard Heat on GitHub Pages

The site is plain HTML, CSS, JavaScript and media in [website](../website). After setup GitHub Pages serves those files at **https://junkyardheat.bawes.net/**. Windows and Mac packages stay on [GitHub Releases](https://github.com/BAWES-Universe/carcombat/releases/latest). The site needs no production web server, API key, package install or game engine. The two `.gdignore` files keep the site and its checks out of Godot’s import scan. The release builders already stage the game from an explicit allowlist.

## Before the first merge

A repository admin and the DNS owner need to do this once. At the time of the Pages check, the source was already **GitHub Actions**, the `github-pages` environment allowed only `main`, and the custom domain was unset.

1. In [Settings → Pages](https://github.com/BAWES-Universe/carcombat/settings/pages), keep **Source → GitHub Actions**.
2. In [Settings → Environments → github-pages](https://github.com/BAWES-Universe/carcombat/settings/environments), check **Deployment branches and tags**. Under **Selected branches and tags**, add the **Branch** rule `feat/integration`. Keep the existing rules. If required approvals are configured, an approver must release each deployment. A green PR check alone does not authorize the branch.
3. Verify control of `bawes.net` in the organization’s Pages settings if needed. In the repository’s **Settings → Pages → Custom domain**, enter `junkyardheat.bawes.net` and save. Do this before pointing DNS at GitHub. An Actions deployment takes its domain from this setting. The [CNAME file](../website/CNAME) records the intended name.
4. At the DNS host for `bawes.net`, add a **CNAME** named `junkyardheat` targeting `bawes-universe.github.io`. Use **DNS only** in Cloudflare. The target has no scheme or repository path. Check for conflicting records on that name. Leave the rest of the zone alone.
5. After GitHub confirms DNS and issues its certificate, confirm **Enforce HTTPS** is enabled. DNS propagation and certificate provisioning can take time.

## Deployment

[Game website](../.github/workflows/website.yml) tests site-related pull requests targeting `feat/integration`. Pull requests cannot deploy. A push to `feat/integration`, including a merge, checks the site, prepares a small release snapshot, uploads only `website/` and publishes it to the `github-pages` environment. Only the final deploy job has Pages write and OIDC permissions. This workflow has no game publishing or server deployment steps.

Use the [Actions runs](https://github.com/BAWES-Universe/carcombat/actions) to check both jobs. If the branch rule initially blocks publishing, add it and rerun the failed job. Manual dispatch is available only once the workflow is on the repository’s default branch. Choose `feat/integration` as the run branch. If the default branch has no copy of the workflow, rerun the latest integration deployment instead. To undo a bad change, revert the site change on a new branch and merge the reviewed revert to integration.

Verify after deployment with these checks.

```sh
dig +short CNAME junkyardheat.bawes.net
curl -fsSI https://junkyardheat.bawes.net/
curl -fsS https://junkyardheat.bawes.net/release.json
```

## How downloads stay current

- Browsers query the public [latest release API](https://api.github.com/repos/BAWES-Universe/carcombat/releases/latest). Opening a page after a new release works even when GitHub’s Actions token published it and no additional release event fired. Visible tabs refresh every ten minutes and returning tabs refresh after one minute away from the last check.
- The resolver accepts published stable `vX.Y.Z` releases and exact versioned filenames from [the release script](../tools/release/publish_release.sh). Each asset must be uploaded, have a nonzero size and have the expected HTTPS URL in this repository. Windows gets the portable ZIP by default. The universal Mac ZIP supports Apple Silicon and Intel. A missing build never borrows an older version. Keep launch instructions aligned with [the release notes](../tools/release/release-notes.md), especially when signing changes.
- During an API outage or rate limit, a deploy-time snapshot less than one hour old can serve the most recent verified links. A release published during that outage can take until the next successful check to appear. An expired or missing snapshot, an unknown format, a withdrawn release or blocked scripts leave the permanent GitHub latest-release link available. The committed `release.json` is intentionally empty. No one needs to edit version numbers in the site.
- A local server can read the public API directly. Use the generated snapshot only when reproducing fallback behavior. Keep credentials out of all public files.

## Local review

Run from the repository root with Node 22.12+ and Python 3.

```sh
node --test tools/website/*.test.mjs
python3 -m http.server 3000 --bind 127.0.0.1 --directory website
```

Open `http://127.0.0.1:3000/`. Test keyboard navigation and touch, macOS, Windows and a phone. Check the platform recommendation and manual alternatives. Test with the API blocked and with JavaScript disabled. Check the ZIP filenames, size and SHA-256 metadata against the real public release before sharing a launch announcement.

## Content and sharing

The opening strip and the Garage share six playable drivers. Selecting a vehicle also changes the featured location. Its pin opens a clean view of that arena. The Garage's **Driver story** opens the corresponding Night Shift encounter in its actual home arena, which can differ from the poster location. **Meet the 26 rivals** is a separate gallery for AI drivers.

The Share actions open the native share sheet where available, then offer clipboard or text selection as fallbacks. These links open the same view in the visitor's language.

- `?story=raider` opens Mishal's delivery bet with Bader.
- `?arena=jal` opens Jal Al-Zor. `?shot=clash` shows a split-screen match.
- `?rival=amal` opens Amal's profile. The gallery loads guest prints when opened.

Update [game.js](../website/game.js) with the playable roster, narrative and map guides and [rivals.js](../website/rivals.js) with the invitational field. The source texts are in [Night Shift](../scripts/game/night_shift.gd), [the grid](../scripts/game/challengers.gd) and [the driver gallery](../scripts/ui/driver_gallery.gd). Keep both languages in each entry. Images use the same IDs as the game. Adding new vehicles or arenas requires matching art and updating the cast or arena counts. See the [website credits](../assets/CREDITS.md#junkyard-heat-website).

The browser remembers only the language setting locally. Music starts on request. The trailer is a shipped website asset fetched on Play. It has English and Arabic sound captions. There are no third-party scripts, analytics or remotely hosted fonts. Test the site from a web server because browsers restrict JavaScript modules on file URLs.
