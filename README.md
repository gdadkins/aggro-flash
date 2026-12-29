# Aggro Flash

A small addon for World of Warcraft: Forever. The edge of your screen flashes on the side of a mob that is about to
attack you: left, right, top for one ahead of you, bottom for one behind you.

It is free, and it is in beta.

## Install

- **By hand:** put the `AggroFlash` folder of this repository into `World of Warcraft/_forever_/Interface/AddOns/`, so that
  `AddOns/AggroFlash/AggroFlash.toc` exists. Then restart the game completely: `/reload` does not load a new addon
  folder.
- Turn on enemy nameplates in the game's options. The addon finds mobs through them.
- Click the eye on the minimap, or type `/af`, to choose how it looks and when it flashes. `/af test` shows the four edges.

[What it shows, every option and every command](AggroFlash/README.md) · [What changed](AggroFlash/CHANGELOG.md)

## Something wrong?

[Open an issue](https://github.com/gdadkins/aggro-flash/issues). Say what you saw, and add a picture of what `/af status` prints.

## Good to know

- It never casts, targets or moves for you, and it sends nothing to anyone.
- Its pictures were drawn for it. The sounds are the game's own and are played from your game, not copied into the addon.

## License

[MIT](LICENSE). World of Warcraft is a trademark of Blizzard Entertainment. This is a fan project, not affiliated with or
endorsed by Blizzard.
