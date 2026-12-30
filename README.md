# Aggro Flash

A small addon for World of Warcraft: Forever. The edge of your screen flashes on the side of a mob that is about to
attack you: left, right, top for one ahead of you, bottom for one behind you. It is free.

**[Get it on CurseForge](https://www.curseforge.com/wow/addons/aggro-flash)**

![An ogre stands to the left of the player, and the left edge of the screen glows red](pictures/ogre.png)

The ogre is to your left, so the left edge lights up. Red means it is dangerous.

Yellow for a bear of about your level, and the bottom edge for something behind you:

<img src="pictures/bear.png" height="200" alt="A bear to the left of the player, and the left edge glows yellow"> <img src="pictures/behind.png" height="200" alt="The bottom edge glows red, above the action bars">

## Make it yours

Fifteen looks, ten ready-made styles, your own colors and sounds, and an arena to try them in. This is Claws:

![Yellow claws reach in from the left edge](pictures/claws.png)

| Styles | When it flashes |
| --- | --- |
| ![The window's Styles page, with the arena and the fifteen looks](pictures/styles.png) | ![The window's When page](pictures/when.png) |

## Install

The easiest way is the CurseForge app: search for Aggro Flash under WoW: Forever and click **Install**. The app also updates it.
Then follow steps 3 to 5.

By hand:

1. Download the file from [CurseForge](https://www.curseforge.com/wow/addons/aggro-flash/files/all) and unpack it. Or on this page, click **Code**, then **Download ZIP**, and unpack that.
2. Move the `AggroFlash` folder inside it, and only that one, into `World of Warcraft/_forever_/Interface/AddOns/`. The file
   `AddOns/AggroFlash/AggroFlash.toc` must exist.
3. Restart the game completely: `/reload` does not load a new addon.
4. Turn on enemy nameplates in the game's options. The addon finds mobs through them.
5. Type `/af test` to see the four edges. The eye on the minimap, or `/af`, opens the window with every option.

[What it shows, every option and every command](AggroFlash/README.md) · [What changed](AggroFlash/CHANGELOG.md)

## Something wrong?

[Open an issue](https://github.com/gdadkins/aggro-flash/issues), or leave a comment on
[CurseForge](https://www.curseforge.com/wow/addons/aggro-flash/comments). Say what you saw, and add a picture of what `/af status` prints.

## Good to know

- It never casts, targets or moves for you, and it sends nothing to anyone.
- Its pictures were drawn for it. The sounds are the game's own and are played from your game, not copied into the addon.

## License

[MIT](LICENSE). World of Warcraft is a trademark of Blizzard Entertainment. This is a fan project, not affiliated with or
endorsed by Blizzard.
