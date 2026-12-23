![Peon Patrol](Art/banner.png)

Peon Patrol checks the scoreboard when a battleground ends and lists the players on your team who were probably AFK. One click opens Blizzard's own report window for that player.

It works in every battleground, including Warsong Gulch, Arathi Basin and Alterac Valley. Made for **WoW Forever** (interface 16001), in English and German.

*Peon Patrol zeigt nach jedem Schlachtfeld, wer in deinem Team vermutlich AFK war. Zum Melden öffnet sich Blizzards eigenes Fenster. Das Addon ist komplett auf Deutsch verfügbar.*

![The result window with test data](Art/window.png)

## How it decides

Every player gets a score from 0 to 100. From 60 points on, they show up in the list. Hover over a name to see where the points came from.

| What happened | Points |
|---|---|
| No damage and no healing | +50 |
| Under 10% / under 25% of the match median | +40 / +20 |
| No honorable kills / hardly any | +15 / +10 |
| Never left the starting area | +40 |
| Stood still more than 80% / 60% of the time | +30 / +15 |
| Was flagged `<AFK>` for a good part of the match | +30 |
| Moved around a lot | -20 |
| Took part in objectives | -40 |

Late joiners are not scored, and neither are matches under two minutes. Time spent dead doesn't count as standing still.

Movement is only measured for your own team, and only if the game shares positions in that battleground. Enemies are judged by the scoreboard alone.

## Before you hit report

A high score is a hint, not proof. Someone guarding a quiet flag can look a lot like someone making coffee. Check the reasons first.

Peon Patrol never sends a report by itself and never posts names in chat. You pick the reason and press the button.

## Commands

| Command | What it does |
|---|---|
| `/bgcheck` | Open or close the window |
| `/bgcheck test` | Show the window with made-up players |
| `/bgcheck scan` | Read the scoreboard again after a match |
| `/bgcheck auto` | Turn opening after each battleground on or off |
| `/bgcheck threshold 70` | Change how many points count as suspicious |

The command isn't called `/afkcheck` for a reason: one stray space and you've typed `/afk` and left your own battleground.

## Installation

Put the `PeonPatrol` folder into `World of Warcraft/_forever_/Interface/AddOns` and restart the game.

## Something wrong?

Open an [issue](https://github.com/sjeutes93/PeonPatrol/issues). The battleground, your game language and the Lua error text (`/console scriptErrors 1` turns those on) help the most. If the wrong person was flagged, add the reasons from the tooltip.

The scoring values sit at the top of `Core.lua` if you want to tune them yourself.

[MIT](LICENSE)
