# Editing the island from above

Two editors, in the phone: **Terrain** (brief O5) and **Decorating** (brief O6). Version 3.0.3.

## Can the game's own editor run on the main island?

Question of brief O6: can `FtrEditLayout`, the actor behind the decorating mode of rooms, be used outdoors?
**Not as it is.** Tried in the running game:

| Tried | Result |
| --- | --- |
| Looked for one on the island | There is none. The game makes it when a room is entered, and not on `MainField` |
| Made one on the island with the game's own function (0x6402e0, actor 11) | It is made, and stays in `wait`. No crash |
| Asked it for its state `select` | It takes the state, and nothing happens: no cursor, no other camera, and the player walks on |

Why is a guess, from reading a part of its code: it waits for things of the UI that seem to be set up for rooms (and the add-on's
garden) only, and the camera's states for it are named after those. It also asks for terrain one cell at a time. That it could be brought to work by
setting up all of that is possible, but was not tried further: it would still lack an overview and an undo.

So both editors are our own (`terrain_map.luau`), and show the island itself from above, or a drawn map of all of it.

## The camera from above

`terrain_live.luau` puts its own place and target into the game's camera while that is made the picture's (0x7a8414, twice a
frame) and gives the game's back before the camera's next update. Where a cell is on the screen follows from the camera's angle
(+0x2cc) and the ground's height: 15 units a level.

- Further away than about 250 units everything is blurred, so the far view sees a wider angle from the same place. Wider than
  1.35 times, the end of the ground that is loaded shows.
- With split screen there is one picture meanwhile, as for the phone. That needs a program in which a mod's hook and the
  runtime's own on the same function both run (`detours.cpp`); before, the runtime's took the place of the mod's.
- The phone has to be away first: it is in the picture otherwise.

## Buttons

| Button | |
| --- | --- |
| A | Select, or put down. Box: two corners. Brush: hold it. Same: all that is joined and alike |
| ZR + A | Take away from the selection |
| Y | Box, brush, same |
| X | What to do with it |
| L, R | Undo, redo. While something is put down: turn it |
| ZL | The island near, the island further away, the map, the map closer |
| - | History: back to after any step |
| B | Back, one thing at a time |

A batch is one step. The steps are gone when the editor is left and on a new day.

## Terrain

- `terrain_tiles.luau` picks the piece of each cell from its neighbours (cliff, river, path, waterfall, corners).
- `terrain_edit.luau` has the rules: a cell is at most one level above those around it, water needs even ground, nothing changes
  below buildings, people, furniture, custom designs or at the coast. Such cells stay as they were, and the editor says how many.
  A batch that would shut in a person or a door is refused.
- What grows on a cell goes up and down with it. Furniture and designs do not, so their cells stay.

**Writing the save.** Bytes that are only written into the map with `mem.write` show at once and are lost, or half there, after
loading: the game notes each change and saves nothing else. So each cell goes through the game's own function (0x1209ff0), and then
the game's steps for a dug cell are run for 3 by 3 cells at a time, 6 of those a frame: collision, ground, grass, models. This holds
for other parts of the save that keep such notes too.

## Decorating

- `decorating_edit.luau` has the rules: a group keeps its shape, what stands on a table goes with it, the ground below each thing is
  even, dry and free. A group is put down as a whole or not at all.
- `decorating_game.luau` takes and puts things with the game's functions: the item layers' `put` and `clear`, the furniture manager's
  `remove`, `Storage.put`. To undo a storing it empties the storage's slots with the function the storage's page uses (0x257c820).
- Nothing can be put on the beach: the field's flags are the same there as in the sea. What lies there can be taken.
- Nor within 3 cells of a home's middle, 4 of another building's, on the plaza, or where a person stands. Mailboxes stay.
- Plants, trees and stones only move when that is on (in the menu or the settings). They are never copied nor stored.
- Copies of furniture cost nothing; the setting "Copy furniture" turns copying off. With "Copies cost their price" on, a copy costs
  the catalog price of each piece, taken from the wallet first and then the savings: nothing is copied when the bells do not suffice,
  and the toast says how many more are needed. The undo gives the bells back, and the redo takes them again, refused when they do not
  suffice. The setting "Everything is free" in the catalog app does not change this: the copies are paid for.
- A direction is the two low bits of the item's third byte: 0 south, 1 east, 2 north, 3 west.
