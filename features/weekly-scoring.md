# Weekly scoring and balance

**Implemented rules · P5** | [Scoring code](../WeeklyScore.lua) · [Simulator](../scripts/simulate-scores.lua) · [Tests](../spec/weekly-score.lua)

Weekly scores reward valuable wins and unusually good rolls. Beating a crowded field earns more than winning a duel; losing to that same crowd costs less. Item level replaces a dungeon whitelist so a leveling alt can compete without making every blue worth as much as endgame gear.

| Title | Who qualifies? |
| --- | --- |
| Roll God | Highest positive score with at least one contested win |
| The Cursed | Lowest negative score with at least five contests, wins included |

Equal qualifying scores share a title. Zero earns neither. A `*` in **Guild → Standings → This Week** marks a provisional score. Click a player to see the breakdown.

## What counts

Use the current weekly lockout, not a rolling seven days. All recorded dungeon and raid instances count. There is no character-level requirement.

- Count resolved 1–100 Need contests and verified main-spec (MS) or soft-reserve (SR) roll-offs with a confirmed top-die award. Count only competitors in the same tier or bracket.
- Exclude world loot, unknown locations, ignored items, Greed, off-spec, ordinary `/roll`s and unverified outcomes. If item level is unavailable, skip the item until the game supplies it, then recalculate in roll order.
- Verified uncontested main-spec or SR epics and legendaries earn a smaller bonus. They do not add a contest, score a die, or extend or break a streak. Solo rares earn nothing.

## How to calculate a score

### 1. Value the item

| Quality | Base value | iLvl 35 | iLvl 60 | iLvl 80 |
| --- | ---: | ---: | ---: | ---: |
| Rare | iLvl ÷ 20 | 1.75 | 3 | 4 |
| Epic | iLvl ÷ 10 | 3.5 | 6 | 8 |
| Legendary | iLvl × 0.15 | 5.25 | 9 | 12 |

Item level measures progression, not how desirable a specific drop is. Quality gives rarer items more weight at the same level. Competition provides a separate signal for sought-after items without maintaining a list of them.

| Outcome | Points before dice |
| --- | --- |
| Contested win | `+base × win multiplier × Favor` |
| Contested loss | `−base × 0.20 × loss multiplier × Curse` |
| Eligible solo award | `+base × 0.25` |

Before competition, streaks and dice, one win offsets five equal-value losses. Solo awards give some credit for receiving loot without treating a guaranteed award as a contested win.

### 2. Account for competition

Count **total eligible rollers, including you**, not raid size. Two rollers is neutral. Each additional roller adds 0.10 to the win multiplier and subtracts 0.05 from the loss multiplier. Caps keep large fields from producing unlimited rewards or cost-free losses. An otherwise verified contest with an unknown field uses neutral multipliers.

| Rollers | Win × | Loss × | iLvl 80 epic win | iLvl 80 epic loss |
| ---: | ---: | ---: | ---: | ---: |
| 2 | 1.00 | 1.00 | +8.00 | −1.60 |
| 3 | 1.10 | 0.95 | +8.80 | −1.52 |
| 4 | 1.20 | 0.90 | +9.60 | −1.44 |
| 5 | 1.30 | 0.85 | +10.40 | −1.36 |
| 6 | 1.40 | 0.80 | +11.20 | −1.28 |
| 7 | 1.50 | 0.75 | +12.00 | −1.20 |
| 8 | 1.60 | 0.70 | +12.80 | −1.12 |
| 9 | 1.70 | 0.65 | +13.60 | −1.04 |
| 10 | 1.80 | 0.60 | +14.40 | −0.96 |
| 11 | 1.90 | 0.55 | +15.20 | −0.88 |
| 12+ | 2.00 | 0.50 | +16.00 | −0.80 |

### 3. Apply the current streak

| Consecutive result | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10+ |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Divine Favor × | 1 | 1.2 | 1.4 | 1.7 | 2 | 2 | 2 | 2 | 2 | 2 |
| The Curse × | 1 | 1 | 1.2 | 1.4 | 1.7 | 2 | 2.5 | 3 | 3.5 | 4 |

Streaks span instances, item qualities and eligible roll types. An opposite result starts a new streak without changing earlier points. Favor starts on win two; Curse waits until loss three because a pair of losses is common. Both curves are capped to limit how strongly they compound with competition.

### 4. Add dice and round

Each contested die adds `(roll − 50.5) ÷ 33`, from −1.5 to +1.5. A high roll can soften a loss. The die is equally lucky at any level, so neither item value nor multipliers affect it.

For an exact match to the UI, accumulate six weekly components: competition-adjusted wins, extra Favor, solo bonuses, dice, competition-adjusted loss costs and extra Curse. The streak extras are the adjusted value times **multiplier minus one**. Round each component once to the nearest tenth, half away from zero, then combine:

```text
weekly score = wins + Favor + solo + dice − loss costs − Curse
```

### Worked examples

- **Two wins and a solo award.** Win two iLvl 80 epics in five-player fields, rolling 90 and 76. Each win earns 10.4. The second adds 10.4 × 0.2 = 2.08 Favor. A solo iLvl 80 epic between them adds 2 without breaking the streak. Dice add `(166 − 101) ÷ 33`. The displayed total is **20.8 + 2.1 + 2.0 + 2.0 = +26.9**.
- **Three lost duels.** Lose three iLvl 80 epics to one opponent each, rolling 10, 30 and 50. Loss costs total 4.8. The third loss adds 1.6 × 0.2 = 0.32 Curse. Dice add `(90 − 151.5) ÷ 33`. The total is **−4.8 − 0.3 − 1.9 = −7.0**. With only three contests, the player does not yet qualify for The Cursed.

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

For each future change, record the old and new values, reason, seed, scenario changes and measured effect here. Change the `rules` table in [WeeklyScore.lua](../WeeklyScore.lua), rerun the same scenarios and `bash scripts/test.sh`, and update the [protocol notes](../DEVELOPMENT.md) when shipping incompatible weights. P1–P4 reports can still show averages but cannot compete against P5 scores.
