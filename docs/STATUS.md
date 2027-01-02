# Status and operator notes

Operator-facing status for Studio in a Box: plan progress, outstanding setup, decisions and deferred issues. The public face of the repo is [`README.md`](../README.md). Keep this file updated at the end of each plan.

## Status (as of 2026-11-05)

Phase 1 is split into three plans: 1a, 1b and 1c.

| Plan | Scope | State |
|---|---|---|
| **1a** Foundation core | Repo scaffold, `policy.yaml`, Bicep skeleton, registry, stage-gate engine, ActionGateway, audit log | ✅ merged to `main` |
| **1b** SDK, ingest, metrics | Game SDK, ports of Tidepool Pals and Hyperline, event ingest, metrics rollup (D1, D7, session length, purchase intent, rating, crash-free), local SQLite and filesystem adapters, local dev loop | ✅ merged to `main` (last commit `00bbc03`) |
| **1c** Console, portal, Azure | Operator console v1 (pipeline board, game pages, Inbox, kill switch), public web portal with a landing page per game, Azure adapters (Cosmos, Blob, Queues, Key Vault), Functions API, deploy to Azure dev | ⏭ next, not yet planned |
| **Onboarding** Contributors + Windows | Windows-safe scripts and CI, compliance for every game file, SDK no-ingest mode, `npm run new-game`, Pages test builds, START-HERE guide (`docs/superpowers/plans/2026-11-05-contributor-onboarding.md`) | ✅ merged to `main` (last commit `7f0dca9`); GitHub steps pending |

298 tests pass and `npm run typecheck` is clean.

**Phase 1b demo:** `npm run demo:1b` promotes Hyperline to stage 3 (D1 37.9%). Tidepool is held (D1 22.2%, but its rating of 3.69 is below the 3.8 bar).

**Both games play locally.** Tidepool's gray-overlay bug is fixed (a missing `[hidden]` CSS rule). It still needs a full manual playthrough: open a shell, decline +5 Moves, buy something, open the Album.

**Block Barn (added 2026-11-13).** A toddler A-to-Z animal-blocks game, child-directed (`childDirected: true`: no events, no ingest, no prompts), on the shelf, and Hal scores it with five measures (responsive, noDeadEnds, bigTargets, alphabet, calm). Open: a real-iPhone check that speech and sound effects unlock on first tap; Brian's recordings (`docs/block-barn-recording.md`); in-game recording needs HTTPS hosting (a microphone is only offered on a secure page).

**Getaway (added 2026-12-31).** A native Godot crime game, mature 17+, merged to `main` before its first slice is finished so Hal can polish it nightly. Not on the shelf or the test-build site (they list web games only). The story is in `docs/getaway/storyboard.md`, set in the invented city of Larkport, modelled on Baltimore with no real names (`games/getaway/src/city/larkport.gd`); chapter one, the Dock Office job, is in since 0.6.0 (2027-01-01). Since 0.7.0 (2027-01-02) the player's car, the street fronts and the lighting use fetched models, since 0.8.0 so do the people, and since 0.9.0 the traffic and police cars; and since 0.10.0 the HUD, map and menus are redrawn. Since 0.9.0 each player can tune the driving on the pause screen. Still to do in working sessions: chapter two (The Pound), checkpoint 2 (the hunt video) and checkpoint 3 (`docs/superpowers/plans/2026-12-18-getaway-slice.md`). Known: of 32 bot escapes 10 to 12 get away from run to run, about 10 of 16 from level 1 police but at most 2 of 16 from level 2.

## Picking back up

1. **Decide where 1c runs.** Should Plan 1c deploy to Azure, or stay local until the startup credits land? My default: build the console and portal locally first (SQLite and filesystem adapters), then add the Azure adapters and deploy once the subscription exists.
2. Write the Plan 1c document in `docs/superpowers/plans/`, then execute it the same way as 1a and 1b: a branch, TDD per task, a final review, then merge.

### Operator setup still outstanding (Brian)

- Microsoft for Startups credits, then the Azure subscriptions (dev and prod).
- Delaware LLC, then the EIN, then the D-U-N-S number (needed for the Apple and Google organization accounts in Phase 3).
- Domain for the portal.
- GitHub repo `bspindler/gstudio` (private). `main` pushed 2026-11-05. Remaining steps, in this order:
  1. ~~Create the private repo and push `main`.~~ Done.
  2. ~~Confirm CI is green on `build (ubuntu-latest)`, `build (windows-latest)` and `infra`.~~ Done: first run green on all four jobs, 2026-11-05.
  3. Upgrade to GitHub Pro (or an org on Team), then protect `main`: PR plus 1 review, those three checks required, no force-push.
  4. The public home page is `scripts/site/` (`shelf.ts`, used by `npm run dev` and the Pages build alike). Downloads for native games are listed in `scripts/site/downloads.json`; see "Publishing" in `games/getaway/README.md`.
  5. Enable Pages (source: GitHub Actions) and set the repo variable `PAGES_ENABLED=true`.
  5. Only then invite the contributor with write access. Ideally run `docs/START-HERE.md` once on a real Windows machine first.
- Follow-ups parked from the onboarding review: the payment-word check flags "striped" (needs word boundaries); an unquoted `<script src=https://…>` slips past the network check; Hyperline and Tidepool load Google Fonts, which sends visitor IPs to Google on Pages.

### Decisions already made

- **Platform:** Azure plus Bicep. The original brief said AWS and CDK.
- **Local dev:** never requires Azure.
- **Random rewards are earned-only.** Nothing purchasable contains a random reward (`markets.yaml` `paid_random_rewards: false`).
- **Hyperline:** the limited drop and the fake leaderboard were removed. The drop returns in Phase 5 with real caps and real end dates.
- **Rollup:** pure TypeScript, not DuckDB.
- **SDK:** 4xx responses are dropped, not retried.
- **Rate limiting:** deferred to Azure Front Door/WAF in 1c.

### Known minor issues (deferred from the 1b review)

- **M1:** one bad event rejects its whole batch. A stored non-UUID player ID is rejected forever.
- **M2:** `error` event messages can carry PII and have no length cap. Benign errors also lower crash-free.
- **M3:** a back/forward-cache restore extends the old session.
- **M5:** the 2→3 gate counts a player twice when they play on both the portal and our own site.
- **M6:** the SQLite store's compare-and-set does a select, then an update, so it isn't atomic.
- **M7:** `latestMetrics` breaks ties differently from MemoryStore, and the table has no index.
- **M8:** the object store's writes aren't atomic, so a partial write can abort the rollup.
- **M9:** Tidepool's "Open a Shell" card does nothing.
- **M10:** Hyperline's flex card says "Pulled… Season 1" and promises sharing.
- **M11:** a paid continue sends two `level_end` events.
- **M12:** small gaps in the event schema.
