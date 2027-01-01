# Roll God

Every weekly reset, you make the same promise in guild chat: **this is the week I ascend to Roll God.**

Then you roll a 95. Femtio Cent rolls a 96. And suddenly you’re defending your title as **The Cursed**. Again.

**Roll God is a weekly loot competition for your WoW Forever guild.** Get your guildmates in on it, run dungeons and raids, and watch the crown change hands. Every reset gives everyone a fresh shot at glory.

[Download the latest release](https://github.com/jobackman/roll-god/releases/latest) · [Weekly scoring guide](GUIDE.md) · [Report a bug](https://github.com/jobackman/roll-god/issues)

![Weekly overview: Uther holds the crown, Bramble is The Cursed, and two players lost a tie](screenshots/overview.png)

## Who’s winning this week?

Beat half the raid to a shiny new sword? That’s worth more points than beating one guildmate. String a few wins together and you’ll climb even faster. Losing streaks work the other way. [Here’s how scoring works](GUIDE.md#who-gets-the-crown).

| Guild standings | Epic Loot |
| --- | --- |
| [![Weekly scores, roll averages and streaks](screenshots/guild.png)](screenshots/guild.png) | [![Brutality Blade went to Mitra Goldleaf with a 94](screenshots/epic-loot.png)](screenshots/epic-loot.png) |
| Follow the race for the crown. Click a name to see how the points add up. | **Missed raid night?** Catch up on which epics dropped, who took them home and whether Femtio Cent won by one. Again. |

Roll God shares results **peer-to-peer within your guild**. Guildmates can pass along recent Epic Loot reports even after the original raider logs off. The more guildmates use Roll God, the more loot everyone gets to see.

With guild sharing enabled, Roll God also replies to guildmates’ version checks with your Roll God version via a private addon message. A guildmate helping you troubleshoot can request a snapshot of Roll God data. **Nothing from that snapshot is sent unless you click Share snapshot.** Check the player and requested data first: it can include alts, guildmates and loot history.

## About that 95…

Femtio Cent leads 24–17. Pick a rival to see your head-to-head record, closest defeat and recent encounters. If you both lost to someone else, it doesn’t count.

![Rivalries: Femtio Cent beat you 96 to 95 for Shadowcraft Pants](screenshots/hall-rivalries.png)

*All screenshots use demo data. Click any image for a closer look.*

## Bad luck or a crowded raid?

| My Luck | Odds |
| --- | --- |
| [![Distribution of 115 rolls from 1 to 100](screenshots/my-luck.png)](screenshots/my-luck.png) | [![43 wins against an expected 29.3](screenshots/competition.png)](screenshots/competition.png) |
| See where your dice land and how your average compares with random rolls. | Compare your wins with what you’d expect given how many people rolled. |
| **Loot** | **Roll History** |
| [![Win rates by item quality and roll type](screenshots/loot.png)](screenshots/loot.png) | [![Searchable history of Need, Greed, manual and item roll-offs](screenshots/roll-history.png)](screenshots/roll-history.png) |
| Do you save your best rolls for greens? Break down your results by quality and roll type. | Search up to 30 days of rolls. Click a gold result to see the dice. |

## Hall of Fame

| Awards | Champions |
| --- | --- |
| [![Guild titles including King of Greens and Epic Curse](screenshots/hall-awards.png)](screenshots/hall-awards.png) | [![Weekly title holders and the longest reign](screenshots/hall-champions.png)](screenshots/hall-champions.png) |
| No crown? You might still be **King of Greens**. | Look back at past champions and see whose reign lasted longest. |
| **Guild records** | **Personal bests** |
| [![Guild epic loot records including a win with a 7](screenshots/hall-records.png)](screenshots/hall-records.png) | [![Personal records including an 84 that beat 11 rivals](screenshots/hall-records-personal.png)](screenshots/hall-records-personal.png) |
| Someone won Savage Gladiator Chain with a **7**. The guild deserves to know. | Relive the time you beat 11 rivals, or the time you lost with a 95. |

## Get your guild rolling

**To play:** Extract the `RollGod` folder into `_forever_/Interface/AddOns/`. Tracking starts automatically. Click the minimap die or type `/rollgod` to look around.

Have each guildmate install Roll God to join the standings.

Flying solo? You can still track your Need, Greed and 1–100 `/roll` results, check your luck and keep tabs on Femtio Cent.

## Development

See the [development guide](DEVELOPMENT.md) for setup, tests and screenshot generation.
