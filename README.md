# Roll God

A **WoW Forever** addon that tracks your Need, Greed and standard 1–100 `/roll` results. See who won a loot roll, revisit a dungeon or raid, and find out who’s winning the loot they want in your guild.

[Download the latest release](https://github.com/jobackman/roll-god/releases/latest) · [Report a bug](https://github.com/jobackman/roll-god/issues)

![Weekly Overview with the guild crown, two Spotlight awards, and personal loot stats](screenshots/overview.png)

*Roll God’s weekly Overview, shown here with sample data.*

## Getting started

Extract the `RollGod` folder from the release ZIP into `_forever_/Interface/AddOns/`. Tracking starts automatically. Click the **minimap die** or type `/rollgod` to open the window. Roll God works solo; guildmates need their own copy to appear in shared standings.

**Experimental Gargul support:** If you have Gargul loaded, `/rollgod session` can show the item for your latest accepted 1–100 roll and the recipient when an award matches. Eligible epic awards can also appear in Guild → Epic Loot when sharing is enabled. The die still counts as Manual, not as Need or Greed.

**Raid chat fallback:** Without a native roll-off, `/rollgod session` can label your manual 1–100 with an item from the raid leader or master looter. Recognized English requests include Gargul’s timed MS/OS announcement, `Roll for [Item]` and `[Item] SR roll now`. The `Raid chat` label is a private inference, not proof of eligibility or a win. Bare links alone don’t count.

## Who gets the crown?

Use the bottom tabs to switch between **Today**, **This Week**, and **All Time**. Today starts at midnight UTC; This Week starts on Monday UTC. The **Overview** opens on This Week, with the crown and up to two clickable guild awards. Spare slots show personal highlights: rolling both a natural 1 and a natural 100 earns **Dice Whiplash**, while **Cold Snap** highlights a streak below 25. Your loot average and best roll are the fallbacks.

The **Roll God** is the player with the most confirmed, contested **Need or roll-off wins** on **Rare (blue) or better** loot in the selected period. A Gargul roll-off (including SR) counts once the award confirms a win against at least one other accepted 1–100 roller. Greed, solo rolls, ordinary `/roll`s, and awards without verified dice don’t count. Losses don’t affect rank, and equal win totals share the crown. Roll-offs still count as Manual in your dice stats and don’t affect Roll Peasant. Past roll-offs are not backfilled; guildmates need the updated addon to see roll-off wins in standings.

**Roll Peasant** is the flip side: most confirmed losses on those same rolls, with at least three losses to earn the spotlight. Equal loss totals share it, and wins don’t cancel losses. When a new result puts you in the sole lead for either weekly title, you and online guildmates with sharing enabled can see its celebration and a chat replay.

**All Time** counts eligible results still in your history and preserves them going forward as history expires. Older archived totals can’t be filtered by rarity, so they don’t carry over. Guildmates on older versions can still share luck stats, but need to update to report results for either award.

## Your rolls and your guild

- **Guild:** Scroll and sort the [standings](screenshots/guild.png), then select a player to see their Need and Greed averages, crown record, and report status. [Awards](screenshots/guild-awards.png) shows only earned titles. **Two Hats** rewards equal Need and Greed counts. **King of Greens** counts Uncommon items won, including uncontested wins. **Blue Ribbon** counts only contested Rare wins. Both require at least two confirmed Need or Greed wins. **Epic Curse** goes to the most confirmed losses on Epic Need rolls (at least two); the average losing roll is shown for context and doesn't break ties. Some awards have lower roll minimums for Today.
- **Guild → Epic Loot:** Browse reported epic awards from recorded dungeon and raid visits, including runs with outside groups. You can report an item even if you passed or never rolled. Roll God uses confirmed Blizzard Need and Greed winners, plus Gargul awards recorded or received by your client. The list shows the guild recipient when known. Select an item to see available dice and guildmate rolls. **SR** means Gargul flagged the recipient as having reserved the item. **Awarded** without dice is a confirmed award, not evidence of an uncontested roll. Observed awards can label an existing roll in Roll History, but never create rolls or change stats or standings.
- Several clients can witness the same award. Roll God uses Gargul's shared award ID to avoid duplicates. It groups likely matching roll reports by type, item, instance, winning roll and complete dice within ten seconds. Ambiguous matches stay separate. This isn't a boss drop log: unawarded items and awards no sharing client can see may be missing.
- **My Luck:** See your [distribution and streaks](screenshots/my-luck.png) for loot, Need, Greed, or manual rolls. [Competition](screenshots/competition.png) tracks confirmed outcomes, close calls, ties, and rivals. [Loot](screenshots/loot.png) breaks down averages and contested win rates by item quality and shows what you’re still chasing or finally won. Click a highlight with contest details to see the exact roll. **All Time** shows lifetime totals, but individual highlights and loot stories use the last 30 days.
- **Adventures:** Browse the last 30 dungeon and raid visits. **Summary** and **Awards** show stats and awards for reporting players, not the full group roster. [My Loot](screenshots/adventures.png) shows your Need and Greed outcomes, closest Need win and loss, and a scrollable list of loot won. Item-level details expire after 30 days.
- **Roll History:** Use its independent **Today**, **This Week**, and **Last 30 Days** tabs. [Search by item name or ID](screenshots/roll-history.png), or filter by choice, quality, and result. Choose **Roll-off** to find item-linked manual rolls. They also remain under **Manual**. Roll God checks Gargul’s local award history for your exact die and roll time in the same visit. Without Gargul or a raid announcement, a cached guild award can identify your roll if it names you and your exact die within two minutes of the roll in the same raid visit. The tooltip marks these matches as inferred. Ambiguous rolls stay unassigned. **SR** on your row means Gargul marked you as the reserved recipient. Hover for the source and known winner. Click a gold result to inspect the rolls. Local Gargul awards show recorded participants and MS/OS choices when available. Guild reports show partial data: named guildmates, anonymous dice and the winner when known. **SR** refers to the recipient, not every participant. Greed blocked by Need is recorded without a numeric roll, so it doesn’t lower your average.

### Weekly roll stories

In **This Week → Guild → Awards**, **Robbed** and **Same Die, Different Fate** go to everyone who loses a contested Need roll with a 95+ or matches the winning die and loses, respectively. **Against the Crowd** goes to the biggest field beaten, while **On a Heater** and **The Dice Owe You** go to the longest confirmed Need win and loss streaks. **That'll Do** is for winning with a 25 or lower, **It's About Time** for winning an item after at least two Need losses on it, and **Revenge Roll** for winning your next contested Need roll against the person who just beat you. An unresolved Need roll breaks a streak until its result is known; solo Need rolls don't count.

Your client computes the results from recent local history and shares only earned flags, scores, and example numbers (a qualifying die or a chase length). No item or opponent details are sent. The **Roll stories** count shows how many players reported these awards; an older client can still report ordinary guild standings.

## Settings and privacy

Right-click the minimap die or type `/rollgod settings` to open **Settings**.

- **Ignored items:** Right-click a loot row in **Roll History** to ignore it. To include it again, enable **Show ignored** and right-click it again, or use **Settings → Ignored items**. Frayed Abomination Stitching and Corruptor’s Scourgestone are excluded by default. Personal overrides never affect guild standings or shared visit recaps.
- **Guild sharing** is on by default and uses in-game guild messages. It shares roll summaries and visit summaries, not individual roll records, item links, or contest participant lists. Only guildmates in your group who report a matching visit contribute to your shared recap.
- **Epic Loot sharing** is on by default with guild sharing. Uncheck **Share Epic Loot reports** under **Settings → Guild sharing** to stop sending, receiving and relaying reports without affecting standings or visit summaries. Reports include item ID, instance, time, result, available counts and dice from the winning Need/Greed tier or accepted 1–100 roll-off pool, and guildmate names for known recipients and rolls. Gargul awards also include their shared ID and any SR flag. Non-guild players stay anonymous. Opting out doesn't recall earlier reports or stop a guildmate reporting a roll they saw.
- **Recent awards:** On first login after upgrading with sharing enabled, Roll God scans the last seven days of recorded visits. With Gargul loaded, this includes saved Gargul awards whose timestamps fall inside a single recorded visit for this character and guild, even if you never rolled. Use **Settings → Guild sharing → Share recent epic results** to retry. Missing Gargul history and unrecorded Blizzard passes can't be reconstructed. Each character caches up to 100 reports per guild for seven days from the original award. Guildmates with sharing enabled can relay cached reports. Update Roll God to see the new observed awards.
- **Roll celebrations:** Natural 1s, natural 100s, and confirmed ties at any number on Rare or better loot leave a banner and a clickable **[Replay]** in local chat. This covers Blizzard Need rolls and verified Gargul 1–100 roll-offs. Roll-off celebrations wait for the award; ordinary `/roll`s don’t qualify. A tie shows the actual roll and whether you won or lost. With guild sharing enabled, only the winner shares the showdown with online guildmates on a compatible version. The live event shares the item ID, quality and result, not links or opponent names. Turn off **Show guildmate roll celebrations** or mute **Guild celebration sounds** under **Settings → Roll celebrations**. Replays never send another guild message.
- **Temporary guild sync test:** Choose **Help test guild sync** in Settings to let your next Need roll send one diagnostic packet to your guild, regardless of rarity. It includes the item ID, not your die value or opponent names. It is off by default and stays armed across reloads for up to 24 hours, until one packet is sent or you cancel. Packaged clients do not display the test event.
- **Same-guild alts:** Log into each character once after updating. Logging out or reloading saves a standings summary locally for your other characters on this account, even with guild sharing off. Roll history and settings stay character-specific.
- Standings reflect the latest reports you’ve received. Turning sharing off stops sending and receiving without deleting summaries others already received. **Forget report** lets you remove a guildmate’s cached standings until they share again.

## Development

See [DEVELOPMENT.md](DEVELOPMENT.md) for simulator setup, tests and releases, and [DESIGN.md](DESIGN.md) for the UI guidelines.
