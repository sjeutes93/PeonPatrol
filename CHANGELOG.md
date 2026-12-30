# Changelog

## 2.4.0

- New look: warmer colors, rounded shapes, larger rows and more space
- Calmer color strip. Normal play is teal now, yellow means standing around and red means inactive, so trouble stands out
- Suspicion shown as a big number with a meter, and reasons as bars by weight
- Match numbers as tiles, and one dot per teammate for a quick overview

## 2.3.0

- After a report, "Tell the team" puts a short line into the chat box. It names nobody, and nothing is sent until you press Enter
- Players can be reported from the live view during the match

## 2.2.0

**Finds the ones it missed**
- One quick hit was enough to slip through. Output and kills are now measured against the rest of the match in finer steps
- Close calls show up in the suspects tab as well, marked as unclear
- Being hit no longer counts as fighting for players who did next to nothing
- Teammates who joined later are compared for the time they were there
- Saved matches are scored again with the new rules

**New**
- Short introduction on first login, `/bgcheck tutorial` shows it again
- See how many Peon Patrol users on your team have reported a player already. Optional, you decide in the introduction. It never changes a score
- "Mark as fine" is gone, it confused more than it helped

## 2.1.0

Suspects now show up while the match is still running.

- Fixed: the live view had nothing to go by, because the game hides player positions from addons in battlegrounds. The detection no longer relies on them
- Live view shows the real damage, healing and kills of your team
- Live team map: the selected player is the big orange dot, so you can see whether they hold a base or sit in the starting area
- New live verdict "Take a look" for players nobody has seen doing anything for a while
- A private chat line when somebody on your team looks AFK (can be turned off)
- Defenders are recognised by fights, casts and being alert near you
- The movement path from 2.0 is gone, it could not work in battlegrounds
- Saved matches from 2.0 are cleared once

## 2.0.0

Peon Patrol can now tell a defender from somebody who is asleep.

**Detection**
- Follows your teammates during the match: position, small steps, casts nearby, combat, and the game's own inactivity flag
- Recognises players who guard a base, tower or graveyard and stay alert
- Longest stretch without any sign of life counts the most, even right next to a flag
- Notices players who are attacked and do not react
- Clear verdicts: AFK, Suspicious, Unclear, Defender, Active, Joined late, Disconnected

**Window**
- New flat design with a colour strip that shows each player's whole match
- Detail panel with movement map, reasons and one plain sentence per player
- Tabs for suspects, your team and enemies, sortable columns
- Live view during a battleground
- History of the last 10 matches
- Settings, minimap button, adjustable size

**Also new**
- Mark players as fine so they are never listed
- See who stood out in earlier matches

## 1.0.0

First release.

- Lists likely AFK players after every battleground, with the reasons for each score
- Opens Blizzard's report window for a player
- Optional view of the whole team and of enemies
- English and German
