# Weekly balance · P5

[Player scoring guide](../GUIDE.md) · [Simulator](../scripts/simulate-scores.lua) · [Scoring tests](../spec/weekly-score.lua)

## Reproducible balance baseline

Run from the repository root. Arguments are weeks, seed and optional loss percentage. Omit the percentage to use the current production setting.

```sh
lua5.1 scripts/simulate-scores.lua 10000 42 20  # P5 baseline
lua5.1 scripts/simulate-scores.lua 10000 42 10  # same rolls, lower loss cost
```

Each synthetic week compares one independent player per row. Opponent dice determine wins, with uniform tie breaks at the top. The players compete for titles, not against one another for the same drops. Title percentages include shared titles. These are controlled comparisons, not forecasts for a particular guild.

| Scenario | Loot | Contests | Rollers | Mean | Median | Negative | Roll God | The Cursed |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Leveling | Rare 35 | 10 | 3 | +4.3 | +4.1 | 24.7% | 0.6% | 4.8% |
| Leveling busy | Rare 35 | 30 | 3 | +12.6 | +12.6 | 13.8% | 7.5% | 3.6% |
| Dungeon | Rare 60 | 10 | 3 | +7.5 | +7.2 | 21.5% | 2.5% | 5.0% |
| Raid duel | Epic 80 | 10 | 2 | +37.9 | +35.8 | 4.7% | 63.0% | 1.3% |
| Raid group | Epic 80 | 10 | 5 | +6.3 | +7.0 | 37.7% | 9.6% | 20.9% |
| Raid crowded | Epic 80 | 10 | 15 | −2.7 | −11.9 | 51.7% | 3.6% | 39.7% |
| Raid + two solo epics | Epic 80 | 10 | 5 | +10.7 | +11.2 | 34.4% | 13.5% | 15.6% |

### What to investigate next

- **Field size:** duels dominate crowns. A fair player loses ten straight rolls about 50% of the time in a 15-player field, versus 0.098% in duels. Curse currently treats both as the same streak. Compare streak behavior across field sizes before changing the global loss cost.
- **Volume:** tripling leveling contests raises crown frequency from 0.6% to 7.5%. Check whether real players see similar volumes before adding restrictions.
- **Solo loot:** two iLvl 80 solo epics add exactly four points to an otherwise identical week. The two five-roller scenarios use independent dice, so their sample means need not differ by exactly four.

## Balance history

| Version | Change | Rationale |
| --- | --- | --- |
| P4 | Fixed raid, dungeon and rare prizes; selected dungeons only; flat loss cost. | Previous baseline. It could not distinguish item levels or field sizes. |
| P5 | All dungeons, item-level and quality valuation, 20% loss cost, 25% solo bonus, competition multipliers and softer streak caps. | Reward progression and contested wins while keeping leveling characters eligible. First simulated baseline above. |

For each future change, record the old and new values, reason, seed, scenario changes and measured effect here. Change the `rules` table in [WeeklyScore.lua](../src/guild/WeeklyScore.lua), rerun the same scenarios and `bash scripts/test.sh`, and update the [protocol notes](../DEVELOPMENT.md) when shipping incompatible weights. P1–P4 reports can still show averages but cannot compete against P5 scores.
