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

## For O8 (homes without a villager, in unused player-house slots)

- `homes.leave(position)` and the stage change under it work for any stage: `PlayerHouse0` to `7` are the players' houses.
- `write(tracker, size, change)` is for any part of the land's save that has its own tracker.
- The remodelling itself cannot be used: Nook, the room and the planner all start from a villager's number. A player's house
  has its own decorating mode, which the game allows to who lives there (`House.isPlayersOwn`): that one check is the start.
- The outside of a player's house: write `Wall`, `Roof` and `Door` (or `Order...` and `construction.finishHouse`), then
  `construction.reload()`.
