# Project Aradell

A single-player prototype of the first zone. The window is one screen of a larger barren wasteland. The camera scrolls. Combat is an active-time gauge on that same map, not an action brawler.

This project is pinned to **Godot 4.8 stable** (10 December 2026). Do not open it in a master build.

## Run it

1. Install the Godot 4.8 stable editor, the standard build, from [the 4.8 archive](https://godotengine.org/download/archive/4.8-stable/).
2. Open this folder in that editor (`project.godot`).
3. Press F5.

The title says **Project Aradell**. Choose a name and one of the four classes, then walk the wastes. The ash scavenger is two screens to the east, on the dirt path.

## Controls

- Move: arrow keys or WASD. Each class has a short walk cycle. The standing frame is the class plate.
- Fight, confirm: Z, Enter, or Space
- Move the command cursor: up and down
- Back out of a target list: X or Esc
- Leave the zone for the title: Esc, while you are not choosing a command

Every class walks at the same speed. The thief's Fleet passive fills the battle gauge about twice as fast as the fire mage. It does not make the walk faster.

## The four classes

Make a new character for each one. One scavenger is enough to try the kit.

- **Fire Mage.** Fire, Wildfire, Conflagration, Kindle, and Cinder. Cinder snaps the fingers and throws a flame. It costs no MP and is about a third of Fire. There is no staff.
- **Witch.** Hex (Slow, Silence, or Blind), Dispel, Polymorph, Glower, Unhex. Polymorph rolls a toad, sheep, chicken, rat, or crab. You do not pick the animal. The sheep is not a kill: it has its own stamina.
- **Illusionist.** Image, Double, Echo, Redirect. Double copies his own sprite. Echo copies another combatant's sprite. The copy is named Image. Two copies at most.
- **Thief.** Steal, Mug, Use, Escape. The scavenger carries bombs, potions, ether, and smoke. Use spends the item you took.

Wait spends the gauge and does nothing, so a silenced witch is not stuck.

Class numbers live in `data/rules.json`. `scripts/sim/rules.gd` resolves a fight from an ability id and target ids. It does not take damage, an animal name, or an item id from the client. There is no zone server in this slice.

## Check the rules without the window

From this folder, with the Godot 4.8 binary:

```
godot --headless --path . -s res://scripts/sim/self_test.gd
```

`SELF_TEST_OK` means the class checks passed.

## Credits

The wasteland plate and the field sprites are Kazuko's. The fire mage has a flame in a raised hand and no staff. Silkscreen is used under the SIL Open Font License (`fonts/OFL.txt`). Godot is MIT; keep the [engine license](https://godotengine.org/license/) with a shipped binary.
