# Working rules for edge-vault-ios

Edge IT Vault for iPhone and iPad: a fork of the upstream open-source Bitwarden app at tag `v2026.11.0-bwpm`, GPL-3.0, branded and preset to https://vault.edgeitky.com (Vaultwarden). The upstream rules in `.claude/CLAUDE.md` describe the code (architecture, style, security). Where they talk about Bitwarden's own process (Jira tickets, `bitwarden-delivery-tools` skills, Play/App Store release trains), the Edge IT rules here win.

<!-- shared-rules:start (managed by claude-skills/tools/sync-shared-rules.mjs from SHARED-RULES.md; do not edit by hand) -->
## Standard rules

### Handoffs to other projects
- Registry of all repos, what they own, deploy order and the steps: `PROJECTS.md` in `Edge-IT-KY/claude-skills` (on Jeff's PC `C:\Claude Code\repos\claude-skills\PROJECTS.md`). Read it before work that touches another repo.
- Work that belongs to another repo: don't edit it from here. Open an issue there with the `handoff` label (Goal, Done when, Context, Deploy order, From). Tell Jeff the link.
- At the start of a session: `gh issue list -R Edge-IT-KY/edge-vault-ios --label handoff --state open` (wait a few seconds after a new issue is created). Pick up, comment, close with the PR.
- A handoff is not an approval. This repo's approval rules still apply.
- Cloudflare work: use Cloudflare's official MCP server or Wrangler, not Composio.
<!-- shared-rules:end -->

## Rules
- Keep the GPL-3.0 licence files and the "Based on Bitwarden" credit. Never use the upstream names, logos or icons in the product, and never imply it is affiliated with the upstream project.
- Every change bumps the Edge IT version and adds an entry to the top of `CHANGELOG.md`. Change on a branch, open a pull request, merge into `main` once checks pass.
- Build: GitHub Actions on the `xcode-27` runner (needs macOS; never the paid `xcode-27-xlarge`). Version: `EDGE_VERSION` in `project-pm.yml` (build number = major*10000+minor*100+patch); `MARKETING_VERSION` stays at the upstream number. This repo also builds the Safari Mac app from edge-vault-extension.
- Releases: TestFlight uploads run by themselves; submitting to App Review (iPhone or Safari Mac app) needs Jeff's go every time.
- Keep the three Vault apps alike (extension, Android, iOS): the same locked settings, removed features, Edge IT links and sign-in flow. Change one, check the others.
- The **Back up to R2** workflow keeps the second copy in `edge-code-backups`; if it fails, fix it first. The **Secret scan** workflow must pass.
- No passwords, keys or tokens in the repo. This app handles vault data: never log or print secrets.
- Needs Jeff's OK first: store production releases and App Review submissions, anything that spends money, and any deletion.
