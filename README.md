![Peon Patrol](Art/banner.png)

Peon Patrol checks the scoreboard when a battleground ends and lists the players on your team who were probably AFK. One click opens Blizzard's own report window for that player.

Made for the battlegrounds in **WoW Forever** (interface 16001): Warsong Gulch, Arathi Basin and Alterac Valley. In English and German.

*Peon Patrol zeigt nach jedem Schlachtfeld, wer in deinem Team vermutlich AFK war. Zum Melden öffnet sich Blizzards eigenes Fenster. Das Addon ist komplett auf Deutsch verfügbar.*

![The window with test data](Art/window.png)

*Drawn from the addon's own layout code with made-up players. `/bgcheck test` shows it in game.*

## AFK or defending?

Both look the same on the scoreboard: hardly any damage, hardly any kills. They don't look the same on the map.

During the match Peon Patrol checks every three seconds where your teammates are and whether they show a sign of life: a step, a cast nearby, a fight. That leads to one of these verdicts:

| Verdict | Meaning |
|---|---|
| **AFK** | 80 points or more. Usually many minutes in a row without a sign of life |
| **Suspicious** | 60 points or more. Worth a look |
| **Unclear** | Contributed little, but there is not enough evidence |
| **Defender** | Guarded a spot and stayed alert |
| **Active** | Took part |
| **Joined late**, **Disconnected** | Not judged |

The strip next to each name shows the whole match at a glance: moving, fighting, at an objective, idle, in the starting area, dead. Click a player for the map with their path and the reasons behind the score.

### What counts

| What happened | Points |
|---|---|
| No sign of life for 2 / 3 / 5 / 10 minutes in a row | +10 / +20 / +35 / +55 |
| The game itself marked them as inactive | up to +40 |
| No damage and no healing | +30 |
| Under 10% / under 25% of the match median | +25 / +12 |
| Was flagged `<AFK>` | +30 |
| Idle more than 80% / 60% of the time | +25 / +12 |
| Never left the starting area | +25 |
| Was attacked and did not react | +15 |
| No honorable kills / hardly any | +10 / +5 |
| Guarded an objective and stayed alert | -35 |
| Stood still elsewhere, but kept shifting or casting | -30 |
| Took part in objectives | -30 |
| Moved around a lot | -20 |
| Fought regularly | -15 |

### What it can't see

- Enemies can't be followed, so they are judged by the scoreboard alone.
- Objectives come from the battleground map. Where the map shows none, like a flag room, alert players are still recognised, just without a place name.
- After a `/reload` in the middle of a match, tracking starts over.

## Before you hit report

A high score is a hint, not proof. Someone guarding a quiet flag can look a lot like someone making coffee. Check the reasons first.

Peon Patrol never sends a report by itself and never posts names in chat. You pick the reason and press the button.

## Commands

| Command | What it does |
|---|---|
| `/bgcheck` | Open or close the window |
| `/bgcheck live` | Watch your team during the match |
| `/bgcheck test` | Show the window with made-up players |
| `/bgcheck scan` | Read the scoreboard again after a match |
| `/bgcheck auto` | Turn opening after each battleground on or off |
| `/bgcheck threshold 70` | Change how many points count as suspicious |
| `/bgcheck reset` | Put the window back in the middle |

The command isn't called `/afkcheck` for a reason: one stray space and you've typed `/afk` and left your own battleground.

## Installation

Put the `PeonPatrol` folder into `World of Warcraft/_forever_/Interface/AddOns` and restart the game.

## Something wrong?

Open an [issue](https://github.com/sjeutes93/PeonPatrol/issues). The battleground, your game language and the Lua error text (`/console scriptErrors 1` turns those on) help the most. If the wrong person was flagged, add the reasons from the tooltip.

The tracking values sit at the top of `Track.lua`, the points in `Score.lua`, if you want to tune them yourself.

[MIT](LICENSE)
