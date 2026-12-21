# Roll God

A **WoW Forever** addon that tracks your Need, Greed and `/roll` results. Compare your luck with guildmates, revisit a dungeon run, or find out how often you really roll a 1.

[Download the latest release](https://github.com/jobackman/roll-god/releases/latest) · [Report a bug](https://github.com/jobackman/roll-god/issues)

![Roll God’s weekly Overview showing the guild crown, Need and Greed champions, and personal loot highlights](screenshots/overview.png)

*Weekly Overview with sample guild data.*

Tracking starts automatically. Click the **die on the minimap** or type `/rollgod` to open the window.

## Who gets the crown?

Choose **Today**, **This Week** or **All Time** to see the standings. Everyone with at least 20 Need and Greed rolls combined in that period qualifies. The highest score wins, and exact ties share the crown.

The score weights your average as if you started with 20 rolls of 50.5. This keeps a short lucky streak from dominating the standings. The more you roll, the closer your score gets to your actual average. Standard 1–100 `/roll` results are tracked separately and never count toward the crown.

## Your rolls and your guild

- **Guild** lets you sort the standings and select a player to see their Need and Greed averages, qualification progress and latest report. **Awards** shows only earned titles, from Epic Curse to Loot Goblin, with lower qualifying counts for Today.
- **My Luck** shows your averages, distribution and streaks. Switch to **Competition** for close calls, ties and rivals, or **Loot** for averages and contested win rates by item quality. All Time keeps lifetime counts, with highlights and loot stories from the last 30 days.
- **Adventures** keeps your last 30 dungeon and raid visits. See group stats and awards, or open **My Loot** for confirmed wins and close Need rolls from the last 30 days.
- **Roll History** keeps 30 days of results. Search by item name or ID, or filter by choice, quality and result. Click a row with a gold result to see who rolled, passed, and won. A Greed attempt blocked by Need has no numeric roll and never lowers your average.

Right-click an item in **Roll History** to ignore it. Use **Show ignored** to bring it back, or manage the list under **Settings → Ignored items**. Frayed Abomination Stitching and Corruptor's Scourgestone are excluded by default. Personal changes never affect guild standings or shared run results.

Roll God works solo. For guild standings, each player needs the addon. Sharing is **on by default** and uses in-game guild messages. Only summaries are shared; individual rolls and item links stay on your character. Standings show the latest reports you've received, so you may see offline guildmates or miss players you haven't been online with.

Right-click the minimap die to open Settings and turn off sharing. This doesn't erase summaries already received by others. **Forget report** removes one guildmate’s cached standings from your character until they share again.

## Development

See [DEVELOPMENT.md](DEVELOPMENT.md) for simulator setup, tests and releases, and [DESIGN.md](DESIGN.md) for the UI guidelines.
