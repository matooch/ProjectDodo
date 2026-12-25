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
- **The outside is what the ids say, not the level.** A new house is written with the villagers' own wall, roof and door:
  Isabelle's are stucco and tiles, the twins' log and shingles. The styles are the villagers' models, found by their names
  (`HouseWallN...`, `HouseRoofN...`, `HouseDoor...`), so a home looks like a villager's house, sign and all. The `Order...` ids
  are written too, so that nothing changes overnight. Homes made before that had a resident's walls and roof; the app gives them
  a villager's when it sees one standing.
- **Trying an outside** (`special.show`). A building is an actor of profile 0xd, made by the maker of all actors (0x6402e0) from
  its position, its row in the structure list (at +0x1c) and, by the pointer at +0xd0, what it is: kind +8, row +0xc, wall +0x10,
  roof +0x12, door +0x14. Without that last one it stands there without walls. The actor keeps it at +0x280, so a home is shown
  another way by copying it, deleting the actor (0x5fb3d0) and making it again two frames later. The island is not loaded again
  and the save is not touched until the player keeps it.
- **The sign.** The game's own words for it need a villager who lives there, so the mod says whose home it is.
- **Decorating** asks two things (at 0x2df7294): `House.isPlayersOwn` (0x2815598), and that the level of the player's own house
  (0x256c940) is not 1. So who lives in a tent has no decorating mode, there or here. In these rooms the first says yes and the
  second says at least 2, no more than that, as other things go by the level too.
- **Walking against it**: `construction.reload()` shows the new house, but one walks through it, as the game surveys what can be
  walked on only at the island's first load of a day. `construction.settle()` (`features/construction.luau`) runs the game's own
  survey (0x1284d80) once the island is back; bridges and moves use it too.
- **The plot** is 5 by 4 cells, as for a resident's tent, with a cell before the door: x odd and z even in half cells. Plants and
  stones there go, as they do for the tent; furniture and dropped things block.
- **New residents.** The game gives a tent the first player house that has no structure, so it passes these homes over. With
  none left (six residents and both homes) it takes the tent from the pockets and puts it nowhere. So a resident without
  a house then gets room at once: the twins' home goes first, then Isabelle's. That is done also when the app is switched off,
  but not without the mod, nor in an online session: take a home away first if a seventh resident is to move in then.
- **Who lives there**: the twins and Isabelle, at night. See below.

## Timmy and Tommy at home (brief O12)

`twins_home.luau`, on `at_home.luau`, which has them and Isabelle at home; where they stand and what they say is in
`at_home_rules.luau` (test: `tests/at_home_test.luau`). While their home
stands, `clock.mayClose` lets Nook's Cranny keep the game's hours. Who is home is decided as the player comes in, and stays so
until the player leaves. Nothing is in the save.

- **Making a character.** 0x201d110 of the event action belongs to the photo studio: its manager is missing in every other
  stage, and calling it without one crashes. It ends in the maker of all actors, `ActorMgr` 0x6402e0(manager, from, parent's handle,
  0), which works in any room. The parent is the stage's `NpcActorMgr`, the profile is 10.
- **Who it is comes from the name**: `rcm/AIC:Special/AIF:AI_NPC_Rct` is Timmy, `rct/...` Tommy; the last part is how they behave.
  `AI_NPC_Rct` does nothing indoors but wait and look at the player. `AI_NPC_Rcm` asks for flags of the story, so it is not used.
- **Two at once**: nothing in the game stops a second Timmy. The feature makes them only when neither is in the room.
- **What they do and say** is one event action, `NpcChangeAIState`, which names a state and a conversation. In their home it gets
  `cBlockWander` (the walk of the villagers) and an ending of theirs that is a single message. The words are replaced as the message is
  shown: 0x1aa33e4 has it as 16-bit text, with room for 2048. The second voice is the game's own small letters. Hooks of
  these actions need `.run`, not `.start`: they are over at once.
- **Is the shop closed?** The game's own answer, 0xfafca8, for `Market`. It counts Early Bird and Night Owl in, and says 1 for closed.
- **While decorating** they are deleted (0x5fb3d0) and made again after it, where there is room then.
- **No room**: two free spaces are looked for that can be walked to from the door; without them nobody shows.
- Not there: sleeping, walking between shop and home, and a check for events that have them elsewhere.

## Isabelle at home (brief O13)

`isabelle_home.luau`, on `at_home.luau`. Nothing is in the save.

- **The empty desk.** The office makes Isabelle with the maker of all actors too (0x6402e0, `sza/AIC:Special/AIF:AI_NPC_Sza`). At
  night that one call is left out and returns 0: the room loads, and Tom Nook does all of theirs.
- **The call** is a stage change to the same room, with the call let through this time. It ends when the player is outdoors.
- **Pajamas.** An outfit is a row of `NpcSpClothSetParam`: 0 and 1 are Isabelle's for the office. Each character of the game has
  models for a few shapes of tops only, and a top of another shape is not worn at all: so the players' pajamas are out, and the
  loungewear (`TopsTexTopTshirtsHRoomwear`, `BottomsTexPantsHalfRoomwear`) is in, with bordered sandals in a color that goes
  with it, and no cap. The user's other choice of bottoms, lace shorts (`BottomsTexPantsHotLace`), is of a shape Isabelle has no
  model for. The row is set each time Isabelle is made, to these or back: the morning announcement (stage `GrowUpTalk`) and the
  events read it as well.
- **Asking.** `screen.confirm` has to hold the player, which the game refuses for one who sits (`chairSitdownWait`). So the question
  comes at the telephone, by where the player stands; the stool only says so.
- **Tom Nook needs Isabelle** for the introduction (`OfficeSzaIntroduction`, every player) and for the talk before the first evaluation
  (`RcoHeardAboutEvaluationStart`, only for who founded the island). Until then Isabelle is at the desk at night too. No player is there
  while the office loads, so that is looked at before.
- **Events** that have Isabelle outdoors are noticed by an Isabelle being there.

## What villagers wear

`wardrobe_game.luau` and the app `wardrobe.luau`. In a `SaveAnimal`, `TopsData`, `CapData` and `AccessoryData` are the outfit of the
moment, which the game chooses anew by itself, and `Usually...` what they like best. One routine, 0x1d3e328(npc), puts on who is
there what differs from the save. So a choice is written into the outfit of the moment, that routine is called, and the mod
looks twice a second whether the game chose something else. Nothing is left behind without the mod: the game chooses again.
