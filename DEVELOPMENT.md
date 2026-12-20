# Roll God development

Use the Forever build of [wow-ui-sim](https://github.com/Osso/wow-ui-sim). Configure it once with your `_forever_` installation. The launcher defaults to `$XDG_DATA_HOME/wow-ui-sim/forever-v0.1.42/wow-sim` (`~/.local/share` if unset). Set `WOW_SIM_BIN` to override the executable path.

From the repository root:

```sh
./scripts/test.sh       # Requires lua5.1 for spec/stats.lua, then runs simulator tests
./scripts/simulate.sh   # Interactive session; try /rollgod in chat
```

Each launch links this checkout as `RollGod` in a temporary AddOns directory and uses a disposable WTF directory. Simulator SavedVariables loading is disabled. The standalone Lua test serializes and reloads a fixture to verify history and lifetime totals independently of client disk writes. The launcher permits mismatches with the simulator's pinned UI; the smoke test explicitly checks Forever interface 16001.

`RollGod.toc` lists runtime files in load order. Keep simulator tests out of the TOC. `Core.lua` initializes the per-character `RollGodDB` on `ADDON_LOADED` and registers the status command. See [PLAN.md](PLAN.md) for upcoming features.

## Checking capture

Run `/roll`, then `/rollgod` to see the session count and latest result. `/roll 1-99` should not increment it. A reload clears the session counter, not the saved statistics. Compare `/rollgod stats` before and after a client reload. Use `/rollgod stats today` or `/rollgod stats week` for shorter periods (UTC midnight, Monday week start). Loot combines Need and Greed only. Streaks are consecutive results within each category.

Each character has separate records per realm/guild, plus a private unguilded bucket. Unresolved guild identities are kept separate. Nothing is shared yet. Individual results are retained for 30 days, pruned on load and on the first roll of a new day. Aggregates survive pruning. Instance IDs identify maps, not unique runs.

`tests/capture.lua` feeds synthetic Forever messages directly to the registered listener. In a group, compare the count with your own numeric Need/Greed results, especially losses. Choices and winner-only notifications are deliberately ignored. If results are missing, note the exact chat text, locale and whether detailed loot messages were enabled. The simulator cannot confirm which messages the server delivers.

## Releases

Run `./scripts/test.sh` locally before tagging. With a GitHub remote named
`origin` configured, push the release commit and a new version tag, for example:

```sh
git push origin main
git tag -a v0.1.0 -m "Initial release"
git push origin v0.1.0
```

Only tags matching `vMAJOR.MINOR.PATCH` trigger `.github/workflows/release.yml`.
BigWigs Packager targets Forever (`-g forever`), replaces the TOC version
token and publishes the ZIP to GitHub Releases using the built-in GitHub
token. No custom secrets are required. The ZIP should contain a single
`RollGod/` folder with the TOC and runtime Lua files. Keep development-only
paths in the `.pkgmeta` ignore list.
