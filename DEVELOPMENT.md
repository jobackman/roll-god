# Roll God development

Use the Forever build of [wow-ui-sim](https://github.com/Osso/wow-ui-sim). Configure it once with your `_forever_` installation. The launcher defaults to `$XDG_DATA_HOME/wow-ui-sim/forever-v0.1.42/wow-sim` (`~/.local/share` if unset). Set `WOW_SIM_BIN` to override the executable path.

From the repository root:

```sh
./scripts/test.sh       # Run tests/*.lua in the simulator
./scripts/simulate.sh   # Interactive session; try /rollgod in chat
```

Each launch links this checkout as `RollGod` in a temporary AddOns directory and uses a disposable WTF directory. SavedVariables loading is disabled, so these tests check initialization, not persistence across sessions. The launcher permits mismatches with the simulator's pinned UI; the smoke test explicitly checks Forever interface 16001.

`RollGod.toc` lists runtime files in load order. Keep simulator tests out of the TOC. `Core.lua` initializes the per-character `RollGodDB` on `ADDON_LOADED` and registers the status command. See [PLAN.md](PLAN.md) for upcoming features.

## Checking capture

Run `/roll`, then `/rollgod` to see the session count and latest result. `/roll 1-99` should not increment it. A reload clears the session. Capture currently works without guild membership for testing; nothing is shared.

`tests/capture.lua` feeds synthetic Forever messages directly to the registered listener. In a group, compare the count with your own numeric Need/Greed results, especially losses. Choices and winner-only notifications are deliberately ignored. If results are missing, note the exact chat text, locale and whether detailed loot messages were enabled. The simulator cannot confirm which messages the server delivers.
