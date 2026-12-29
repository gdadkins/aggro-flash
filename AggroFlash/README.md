# Aggro Flash

For World of Warcraft: Forever. When you get close enough for a hostile mob to attack you, the edge of your screen
flashes on the side the mob is on: left, right, top when it is ahead of you, or
bottom when it is behind you.

## What it shows

- One flash at about 20 yards, farther out for mobs above your level. A second at about 10 yards, if your class has a
  way to tell so short a distance.
- The color is the mob's level color: green, yellow, orange or red. Elites and bosses are always red.
- One pulse when a mob attacks that had not flashed, or joins your fight, and an orange one when a mob walks up while you fight and stand still.
- The bottom edge when a mob is behind you: one you saw before and now back into, one between you and the camera, or one
  you never saw that starts a fight.
- In dungeons and raids it flashes only for mobs that attack you, because your group walks up to everything there. Under
  When you can have it flash there as it does outside, or not at all.
- A sound when a mob you have not targeted attacks you: a chime for easy mobs, a clear warning for mobs of your level, an aggressive one for dangerous mobs.

You choose how the flash looks. Nothing you change there affects when a mob flashes.

## The window

Click the eye on the minimap, or type `/af`.

- **The arena.** Drag the creature towards you: the arena's edges flash as your screen would. Click it for another
  creature. The small view from above lets you put it anywhere, also behind you. Ambush! sends five at once.
- **Fifteen looks.** Glow, blade, arrows, claws, fangs, eyes, flames, storm, frost, thorns, web, runes, skulls, slime and
  stars. Elites and bosses can have a look of their own, or each flash can pick one for itself.
- **Styles.** Ten whole looks at one click, and four places to keep your own.
- **Feel.** Five rhythms, the size, the strength and the speed, how the color moves (still, white-hot, shimmer or
  rainbow).
- **Sounds.** One for each danger, from 24 of the game's own sounds, or a ready-made set. One set lets each mob use its own
  voice. Silent is there too.
- **Colors.** Five sets, one of them for color-blind players, pick each color yourself, roll five new ones, or have a
  random color for every flash. A random color no longer tells you how dangerous the mob is.
- **When.** How much it flashes: for every mob you come close to, once for each group, or only when a mob attacks you.
  Then the distance of the first flash (20, 25 or 30 yards) and which mobs flash.
- **Record.** How many surprise attacks flashed first, your longest row of them, and why the last ones were missed.
- **Reflex test.** Eight flashes: click the side. Your best time is kept for each look, so you can see which one you
  notice fastest.
- **Look code.** One line of text with your whole look. Copy it for a friend, or paste theirs.

The eye on the minimap follows your cursor, blinks when something flashes, and sleeps while the addon is off. Right-click it to turn the
flash on or off, turn the mouse wheel over it for the next look, and drag it where you like.

## What it needs

Enemy nameplates must be on, because the addon finds mobs through them. A mob you never had on
your screen cannot flash before it attacks. One you saw in the last 30 seconds can: the addon remembers about where it
stood, but not where it walked since.

The game does not tell addons the exact distance to a mob, and in a fight only your own spells can measure it. So the
distances are estimates, and some mobs will still surprise you.

## Options

Everything is in the window. These also work from chat, with `/af` or `/aggroflash`:

| Command | What it does |
| --- | --- |
| `/af` | Opens the window |
| `/af on`, `off` | Turns the flash on or off |
| `/af test` | Shows the four edges, the bottom one with its sound |
| `/af grey`, `green`, `yellow`, `orange`, `red` | The lowest color that flashes (green at first) |
| `/af every`, `group`, `attacks` | How much it flashes (every mob at first) |
| `/af fight` | Mobs that join your fight |
| `/af behind` | Mobs you cannot see |
| `/af calm` | Fewer flashes for easy mobs: grey, green and yellow mobs stay silent while you ride, are in a group or have them targeted |
| `/af dungeons` | Flash in dungeons and raids (on at first) |
| `/af inside` | In dungeons and raids flash only when a mob attacks you (on at first), or as you chose for the open world |
| `/af minimap` | The eye on the minimap |
| `/af AF1:...` | Uses a look code |
| `/af status` | How many attacks it warned of, and why it missed the last ones |
| `/af clear` | Starts those counts again |

## Something wrong?

Tell me at https://github.com/gdadkins/aggro-flash/issues or in a comment on the addon's CurseForge page. Say what you saw, and
add a picture of what `/af status` prints.
