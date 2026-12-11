# CI workflow (staged)

`verify.yml` is ready but **cannot be committed to `.github/workflows/` yet**: the `gh` token on the
build box has scopes `repo, read:org, gist, admin:public_key` and no `workflow` scope, so GitHub
rejects any push that adds a workflow file.

Unblock (one command, one time, on the box that owns the token):

```bash
gh auth refresh -h github.com -s workflow
```

Then move it into place and push:

```bash
git mv docs/ci/verify.yml .github/workflows/verify.yml
git commit -m "ci: add verify workflow" && git push
```

The workflow runs the import gate, both assertion suites, and captures `shot.png` + `overview.png`
as artifacts on every push and PR — so no agent's laptop is the source of truth.
