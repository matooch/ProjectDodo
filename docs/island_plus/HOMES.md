# Homes: editing every villager's house (O7), and what O8 can use

The game has all of it: Tom Nook's remodelling of a villager's home, which it gives to those who finished the add-on. It runs
for any villager with a house, without the add-on's progress. `homes_game.luau` opens it and `homes.luau` is the phone app.

## How it works (3.0.3)

- A villager's house is the stage `NpcHouse0` to `NpcHouse9`, by the number of the house. With the land flag
  `NpcInteriorCoordinate` on, it loads with Tom Nook, the catalogue, the decorating mode, wallpaper and floors.
- The flag `UISelectedNpcVillagerIndex` (the villager's number plus one) says whose room is planned. The planner of the
  outside does NOT read it: it takes the number at `+0x80` of what the residents' cards chose last. Set both, or the
  outside is another villager's.
- "All done" leaves the plan in the save: the inside in a `SaveNpcEditRoomReserve` per villager, the outside in the house's
  `Order...` fields. The villager's memory flags `TodayReserveCoordinateHouseInterior` / `...Exterior` mark them. The next
  day moves them in. `homes.finish` does those two steps at once, with the game's own function for the room.
- The conversation ends with a change to Resident Services. The action `SystemRequestChangeStage` is replaced while our visit
  is on, and goes to where the player stood.
- Every write is told to the save the way the game does it (`write` in `homes_game.luau`), or the next save undoes it.
- `FtrList`, what the villager moved in with, is never touched: once `NpcEditRoom` has its first bit, the game shows that.
- Tents are left out. They become houses in the night after the villager's flag `NnpcHouseBuilt`.
- A villager's bed, seats and way to the door are left to the game: Tom Nook refuses a room without space at the door, and
  the villagers' own logic for edited rooms is the add-on's.

Not done: other players' houses (D14). `House.isPlayersOwn` is where to start, and it needs a save with two players.

If the game is closed in the middle, a plan that was already "all done" is moved in by the game the next day.

## Homes for Isabelle and the twins (brief O8)

App "New homes" (`special_homes.luau`): choose a plot on the map, walk in and decorate as at home, choose walls, roof and door,
move the home, take it away. The game side is `special_homes_game.luau`.

- **They cost no villager's place.** The save has eight player houses, all made, with owner -1 until a resident moves in.
  Isabelle's is number 7, the twins' number 6. A home is that house with `HouseLevel` 8 (all rooms), an outside, and a structure
  (id = number + 1) on the map. No owner is written and nothing is added to the save, so the game loads it without the mod:
  the house stands, can be entered and is lit; only decorating inside is then not offered.
- **The outside is what the ids say, not the level.** New houses have the tent's wall, roof and door (7, 4, 7). With those a
  house of level 8 still looks like a tent. All styles of model names with `04` are for the full size. The `Order...` ids are
  written too, so that nothing changes overnight.
- **Decorating** is allowed by `House.isPlayersOwn` (0x2815598) alone. It says yes in these rooms.
- **Walking against it**: `construction.reload()` shows the new house, but one walks through it. A stage change to `MainField`
  (`homes_game.leave`) makes the collision, too.
- **The plot** is 5 by 4 cells, as for a resident's tent, with a cell before the door: x odd and z even in half cells. Plants and
  stones there go, as they do for the tent; furniture and dropped things block.
- **New residents.** The game gives a tent the first player house that has no structure, so it passes these homes over. With
  none left (six residents and both homes) it takes the tent from the pockets and puts it nowhere. So a resident without
  a house then gets room at once: the twins' home goes first, then Isabelle's. That is done also when the app is switched off,
  but not without the mod, nor in an online session: take a home away first if a seventh resident is to move in then.
- **Nobody lives in them yet.** The people of a room are chosen by the game's NPC manager. What was found: an event action
  makes any NPC at a place (0xbb0e60: a label, a kind, position and angle, then 0x201d110(manager, that, 0, 1); the manager is at
  +0x175a0 of what 0x4ab3968 leads to). Not tried in a house, nor what they would do and say there, nor keeping them out
  of the shop and the office meanwhile.
