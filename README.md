![Peon Patrol](Art/banner.png)

Peon Patrol checks the scoreboard when a battleground ends and lists the players on your team who were probably AFK. One click opens Blizzard's own report window for that player.

Made for the battlegrounds in **WoW Forever** (interface 16001): Warsong Gulch, Arathi Basin and Alterac Valley. In English and German.

*Peon Patrol zeigt nach jedem Schlachtfeld, wer in deinem Team vermutlich AFK war. Zum Melden öffnet sich Blizzards eigenes Fenster. Das Addon ist komplett auf Deutsch verfügbar.*

![The window with test data](Art/window.png)

*Drawn from the addon's own layout code with made-up players. `/bgcheck test` shows it in game.*

## AFK or defending?

On the scoreboard both look the same: hardly any damage, hardly any kills. And in battlegrounds the game doesn't tell addons where players are. Peon Patrol works with what is left: who is in combat, who moves or casts near you, who dies, and whom the game itself marks as inactive.

| Verdict | Meaning |
|---|---|
| **AFK** | 80 points or more. Strong evidence |
| **Suspicious** | 60 points or more. Worth a look |
| **Take a look** | Only during the match: no activity seen for two and a half minutes |
| **Unclear** | Contributed little, but there is not enough evidence |
| **Defender** | Little damage, but seen alert near you |
| **Active** | Took part |
| **Joined late**, **Disconnected** | Not judged |

### During the match

`/bgcheck live` shows your team with real damage, healing and kills. Pick a player and the big orange dot on the map is them. A dot at a base is probably a defender. A dot in the starting area is not.

Addons may show these numbers and dots during a match, but not calculate with them. That last look is yours.

### What counts after the match

| What happened | Points |
|---|---|
| No damage and no healing, or under 3% of the match median | +50 |
| Under 8% / 15% / 30% of the match median | +45 / +30 / +15 |
| Marked inactive by the game | up to +40 |
| Was flagged `<AFK>` | +30 |
| No honorable kills / hardly any / few | +20 / +15 / +8 |
| Stood still in plain sight for 1 / 3 / 5 minutes | +10 / +20 / +30 |
| No activity seen for 5 / 8 minutes | +10 / +15 |
| Hardly any output and never died | +5 |
| Took part in objectives | -30 |
| Seen fighting | up to -25 |
| Seen casting | -5 |

The suspects tab also lists close calls from 40 points, marked as unclear.

### Telling the team

After you reported somebody, "Tell the team" writes a line like *"Peon Patrol: 1 AFK player on our team spotted and reported."* into your chat box. Press Enter to send it or Escape to leave it. It names nobody on purpose: a verdict can be wrong.

### Shared reports

If you agree, Peon Patrol tells other users on your team when you have reported somebody, and shows you how many of them did the same. Only the number is displayed, but like every addon message it carries your character name. It works after the match, never changes a score, and can be turned off in the settings.

### What it can't see

- A defender far away from you whose base is never attacked looks like somebody who is AFK. That's what the live map is for.
- Enemies are judged by the scoreboard alone. An enemy who joined late can look like one who is AFK.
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
| `/bgcheck tutorial` | Show the introduction again |
| `/bgcheck reset` | Put the window back in the middle |

The command isn't called `/afkcheck` for a reason: one stray space and you've typed `/afk` and left your own battleground.

## Installation

Put the `PeonPatrol` folder into `World of Warcraft/_forever_/Interface/AddOns` and restart the game.

## Something wrong?

Open an [issue](https://github.com/sjeutes93/PeonPatrol/issues). The battleground, your game language and the Lua error text (`/console scriptErrors 1` turns those on) help the most. If the wrong person was flagged, add the reasons from the tooltip.

The tracking values sit at the top of `Track.lua`, the points in `Score.lua`, if you want to tune them yourself.

[MIT](LICENSE). The title font is based on Alfa Slab One, under the [SIL Open Font License](Media/Title-LICENSE.txt).
