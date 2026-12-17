# Project Aradell

A single-player prototype of the first zone. The window is one screen of a larger barren wasteland. The camera scrolls. Combat is an active-time gauge on that same map, not an action brawler.

This project is pinned to **Godot 4.8 stable** (10 December 2026). Do not open it in a master build.

## Run it

1. Install the Godot 4.8 stable editor, the standard build, from [the 4.8 archive](https://godotengine.org/download/archive/4.8-stable/).
2. Open this folder in that editor (`project.godot`).
3. Press F5.

The title says **Project Aradell**. Choose a name and one of the four classes, then walk the wastes. Eight level-1 ash rats wait off the path. Each one only bites. The ash scavenger is still two screens to the east, on the dirt path.

## Hot reload preview

The hot reload preview is a game window that stays open on the first zone. When scripts, scenes, art, or `data/rules.json` change on disk, that same window hot reloads the zone. You do not close it, and you do not press F5 again for those changes.

F5 alone opens the title. It does not start the hot reload preview, and a normal play session does not hot reload.

1. Open this folder in Godot 4.8 stable (`project.godot`).
2. In the FileSystem dock, double-click `scenes/hot_reload_preview.tscn`.
3. Press F6 (Play Scene). The window title is **Project Aradell — Hot Reload Preview**. A gold line at the bottom reads **Hot reload preview**.
4. Leave that window open. Walk with the arrows or WASD. The first zone is what the window shows, including whoever is already created. With no character yet, it uses a Fire Mage named Wanderer.
5. When this branch updates, the hot reload preview reloads the first zone by itself after the files settle. The bottom line says **Hot reload preview — waiting for files to settle**, then **Hot reload preview** again.

The same window can be opened from the title: press F5, then click **Hot reload preview**.

From a terminal, with Godot 4.8 on the path:

```
godot --path . res://scenes/hot_reload_preview.tscn
```

Esc in the zone still returns to the title and leaves the hot reload preview. Launch the hot reload preview again to keep watching. Changes to `scripts/hot_reload_preview.gd`, `scripts/game.gd`, or `project.godot` need that fresh launch. Everything else the zone uses hot reloads in the open window.

## Controls

- Move: arrow keys or WASD, including the four diagonals. Each of those eight directions has its own walk cycle. Facing south, the standing frame is still the class plate.
- Fight, confirm: Z, Enter, or Space
- Move the command cursor: up and down
- Back out of a target list: X or Esc
- Leave the zone for the title: Esc, while you are not choosing a command. Esc closes the profile first if it is open.
- Profile: the Profile button. It shows level, HP, MP, and speeds. Level is on the map hint as well.

A killed ash rat leaves the zone. The ash scavenger stays. The result line, such as "Ash Rat falls.", stays up for a moment and then clears. Fleeing still does not heal.

Fleeing or disengaging (the Escape command) does not heal. Hit points stay where the fight left them, and the next fight starts from that number. Walking outside combat for about a minute, then walking further, restores about 1 HP per second up to full. Standing still does not count. The map hint shows the current HP.

The fight plays Andrew's battle theme (`audio/AndrewBattleTheme1.m4a`). Godot plays the same recording as `audio/battle-theme.ogg`. It fades in when the fight starts and fades out when you leave it. Hovering a command shows that command's description in the summary line.

The wasteland ground and the thief's plate are Kazuko's confirmed files. The thief's south-facing walk still starts from that plate.

Every class walks at the same speed. The thief's Fleet passive fills the battle gauge about twice as fast as the fire mage. It does not make the walk faster.

## The four classes

Make a new character for each one. One scavenger is enough to try the kit.

- **Fire Mage.** Fire, Wildfire, Conflagration, Kindle, and Cinder. Cinder snaps the fingers and throws a flame. It costs no MP and is about a third of Fire. There is no staff.
- **Witch.** Hex (Slow, Silence, or Blind), Dispel, Polymorph, Glower, Unhex. Polymorph rolls a toad, sheep, chicken, rat, or crab. You do not pick the animal. The sheep is not a kill: it has its own stamina.
- **Illusionist.** Image, Double, Echo, Redirect. Double copies his own sprite. Echo copies another combatant's sprite. The copy is named Image. Two copies at most.
- **Thief.** Steal, Mug, Use, Escape. The scavenger carries bombs, potions, ether, and smoke. Use spends the item you took.

Wait spends the gauge and does nothing, so a silenced witch is not stuck.

Casts play on the map. Fire, Wildfire, Conflagration, Kindle, and Cinder each have a flame. Hex, Ash Hex, Dispel, Polymorph, Glower, Unhex, Image, Double, Echo, and Redirect each have their own effect. Mug, Strike, Bite, Nip, and Ash Wave play one slash. A Kindle ember stays on the target while Burn is up, and Conflagration keeps a ring on the caster until it lands or fizzles.

Class numbers live in `data/rules.json`. `scripts/sim/rules.gd` resolves a fight from an ability id and target ids. It does not take damage, an animal name, or an item id from the client. There is no zone server in this slice.

## Check the rules without the window

From this folder, with the Godot 4.8 binary:

```
godot --headless --path . -s res://scripts/sim/self_test.gd
```

`SELF_TEST_OK` means the class checks passed.

## Credits

The wasteland plate and the field sprites are Kazuko's. The fire mage has a flame in a raised hand and no staff. Silkscreen is used under the SIL Open Font License (`fonts/OFL.txt`). Godot is MIT; keep the [engine license](https://godotengine.org/license/) with a shipped binary.
