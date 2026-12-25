# Island Plus: implementation briefs

Read [PLAN.md](PLAN.md) first; D-numbers are its decisions. One agent gets one brief plus the common rules.

## Common rules

- Read `modkit/README.md` before writing Luau. Types are in `modkit/games/acnh/types-3.0.3.luau` (search it, it is
  large), events in `modkit/types/acnh/events.luau`, tables in `modkit/types/acnh/tables.luau`.
- One feature is one file in `mods/island_plus/`, with its own setting. It does nothing before day 2 or online: ask
  `gate.active()` (S1).
- **Prove hooks first.** Names marked (guess) are inferred. Log them in the running game before building on them. If a
  hook is not what the brief says, stop and report; do not improvise writes to the save.
- Never commit game data. Extracted output goes to `private/island_plus/`. The repository is public.
- Test on a copied save. Save, quit and reload is part of every test.
- Community mods may be read for ideas. `qol` and `mapicons` are GPL-2.0: do not copy their code.
- Report: what works, what was tested and how, what is still a guess.

## Haiku: reading game data (needs PLAN blockers B1 and B2)

All four are parallel and read-only on the game; each writes one Markdown list to `private/island_plus/`.

**H1 Flags.** From the extracted `EventFlags*Param` tables, list Key, Name, default and maximum for everything about
tools, tool ring, pockets, recipes, swimming, ladder, pole, Island Designer, path/cliff/water permits, bridges, camp,
catalogue, reactions and add-on progress. Names may be Japanese: translate, and keep the original.

**H2 Dialogue and flows.** Find which event flows and message files handle Resident Services construction, move-out,
campsite, amiibo camper, Orville, turnips and Nook Stop tickets. List file, entry and the actions and queries used.

**H3 Items.** From `ItemParam`, `ItemRemake`, `ItemColor`: count and list items by kind, price 0, not orderable, add-on
only, and entries that look internal or unfinished. Output an exclusion list with a reason for each.

**H4 Calendar.** From `CalendarEventParam` and `SeasonCalendar`: every event with label, dates per hemisphere, land
flags and ready days. Mark what is active on each of the 20 dates in PLAN section 4.

## Sonnet

**S0 Build.** Needs B1 to B4. Set up the port with `tools/setup_acnh.py`, run the unmodded game, run the tests that need
no game. *Done:* title screen, an island on day 1 and a saved test island on day 2, both backed up.

**S1 Skeleton and gate.** Needs S0. Create `main.luau`, `metadata.json`, `gate.luau`, `settings.luau` and the one-time
Island Setup screen (`@acnh/screen`) with slots other briefs fill. Day 2 means the second island day, kept in
`game.data`. Back up reminder at first use. Off when a session is online (`SessionMgr`, as the community `timetravel`
mod checks it). *Done:* day 1 identical to unmodded; setup opens once on day 2, never again after reload.

**S2 Unlocks.** Needs S1, H1. Set the player and island flags for tools, tool ring, pockets, recipes, swimming, ladder,
pole, designer app and all permits. Mark recipes learned (`SaveCraftingRecipeCollect`). Put all tools on sale with S5.
Watch for flags that block a tutorial from ever finishing. *Done:* all usable on day 2 morning, no stuck dialogue with
Tom Nook, Isabelle or Blathers over three days.

**S3 Unbreakable tools.** Needs S1. Parallel. Set `tables.ItemOutfitInfo` `BreakDamage` to 65535 for tools. Confirm
65535 means "never" and not "very long"; if not, hook the wear counter. *Done:* 1,000 uses each of a flimsy axe and net.

**S4 Clock.** The clock itself is written: `game.clock_speed = curve` (`runtime/src/day_curve.h`, `game_clock.cpp`,
`tests/day_curve_test.cpp`), chosen in Settings > Game, "A day in 20 min (long daytime)", with real-time sync off. It
stays put while the game is closed (D6) and always shows 5:00:00 and midnight. *Left, needs the game (S0, S1):*
- Check that the game follows it: sky and shadows without visible steps, a new day at 5:00, a measured day of 20 minutes.
  It moves four times a second, by 12 to 36 s of the island's time.
- Pause in menus, dialogue and decorating (D5). `GameClock.speed = "stopped"` stops the game's own clock only: the port's
  goes on and the game may jump when released. If so, the port needs a way for the mod to hold the curve.
- Turn it on at day 2, not before. Shops always open (D7): study the hours table the community `alltime_shops` mod uses.

**S5 Catalog app.** Needs S1, H3. A phone app: search, categories, colour variant, quantity, price (D12), including
add-on items when the add-on is present. Fill `ItemCollectBit` and `ItemRemakeCollectBit`. Deliver with `me:give`, else
`me:store`; charge only for what arrived. Use `ui.borrow` for pictures, not `ui.texture`: that one never unloads.
*Done:* 50 random items over all kinds arrive with the right colour and price; full pockets lose nothing.

**S6 Instant orders.** Needs S1. After an order, deliver what was put in `SavePostingReserveList.ListCatalog`,
`ListMilage` and `ListHotelCatalog`, then clear that entry. Leave the `ListTomorrow*` lists alone (letters, story). Lift
the daily limit if found. Opus reviews. *Done:* ten orders in a row, each arrives once, none again next morning.

**S7 Turnips.** Needs S1. On each new day write `SaveShopKabu.KaburibaKabuka` (buy) and all 14 `ShopKabuka` (sell) from
D11. Allow buying every day through S5's app and selling every day at the shop. Find and stop spoiling. *Done:* 20 days
of buying and selling; 1,000 simulated rolls match D11.

**S8 Bank.** Needs S1. Starter money in Island Setup (D9), a phone app for loans (D10). Own ledger in `game.data`, not
the house `Loan` field, so the house story is untouched. *Done:* borrow, repay, reload; no double payout.

**S9 Tickets in bulk.** Needs S1. Parallel. A screen, opened from the Nook Stop or phone, with a quantity: `Miles.pay`,
then `give`. Limit by room and miles, never charge for what did not fit. *Done:* 1, 10 and 50 tickets, and full pockets.

**S10 Crafting.** Needs S1. Study `WorkCraftInfoSeq` states 7 to 9 (multi-creation). First raise its quantity limit and
allow materials from storage; then a queue of different recipes (D15). *Done:* 30 of one item, a queue of five kinds,
exact material use, a missing material cancels cleanly.

**S11 Airport colour and fruit.** Needs S1. Island Setup entries. Colour: `SaveLand.AirportThemeColor` (u8), try each
value. Fruit: `SaveFg.SpecialityFruit`, then convert existing native trees and the fruit on them. *Done:* visible after
at most one reload; prices follow the new native fruit.

**S12 Camper list.** Needs S1, H2. A searchable list with icons of every villager, opened at Resident Services where the
amiibo camper is offered, and in the phone. Set the visitor through `ActionSetAmiiboCamperNPC` or
`SaveNpcCamp.VisitNpcID`; no amiibo data. The guest appears at once: reload the camp if nothing lighter works. *Done:*
five guests in one day, one of each kind of personality, and inviting one to live here (with O4).

**S13 Ask to leave.** Needs S1, H2. A choice in conversation if H2 finds a flow for it, else a phone list with icons.
Use the game's move-out fields (`SaveNpcVillager.MoveOut*`), not deletion, so memories go to the archive. Immediate per
D13, through O2 once that exists. Opus reviews. *Done:* villager gone, plot reusable, returning later remembers you.

**S14 Fitting room basket.** Needs S1. In `ShopBuyTailorPage` a free button adds what is worn to a basket; one payment
for all, with a list to remove from. Study `checkOut` (0x311d3b0) for bags and full pockets. *Done:* 12 pieces at once.

**S16 Put all away except tools.** Needs S1. Parallel. A button on the home storage, storage shed and similar pages that
moves everything from the pockets to storage except tools. Go through `player.other.ItemBaggage:items()`, keep items whose
`ItemAccessor.toolKind` is a tool, and call `Storage.put` for the rest, only while `Storage.freeSlots` allows. A slot is
emptied only after its `put` succeeded. Skip what the game refuses to store and say how many stayed. Also reachable
anywhere inside your own home. The community `qol` mod shows which page to hook (`StoragePage`); find the shed's page. Settings:
keep tools (on), keep items marked by the player (off). *Done:* mixed full pockets, nearly full storage, stacks and
wrapped presents: nothing lost or doubled after reload.

**S17 Redd every day.** Needs S1, H2, H3. Redd is `Fox` in the game's names (`ActionFoxSetBuyItem`, `QueryFoxIsSoldOut`,
`QueryFoxCheckItemBuyPlayer`). Find how `SaveVisitorNpc.VisitorNpc[7]` brings his ship, and add him without taking the
day's other visitor away. If a day holds one visitor only, call his arrival separately. On each new day refill
`SaveShopGallery` (`ShopItem[6]`, `SoldOut[6]`, `PlayerId[6]`: which are art and which furniture is to be proven)
from works not in the museum (`Museum:isDonated`), at least one genuine (D18), and reset what is sold and each player's
purchase limit. When all art is donated, use the game's own choice. *Done:* ten days in a row, never the same offer twice
running, art can be donated, another visitor still comes.

**S15 Final test.** Needs everything. Fresh island from day 1, two mod years, every feature on, then each off alone.
Remove the mod and load the save. Write player documentation. *Done:* a list of defects with steps to repeat.

## Opus

**O1 Calendar.** Needs S4, H4.
At 5 AM go to the next of the 20 dates with `acnh.setTime`. In `DayChange.apply:before` set `days` to 1 and check
`last`, so weeks are not simulated. Switch other events off through `CalendarEventParam` rows and land flags (D16).
Move birthdays to the nearest played day. Skip the announcement. Years: jump to 2061, 2080 and 2099
and play a day in each, checking weather, the four holidays, letters and saving; raise the port's date picker
(`runtime/src/ui/settings.cpp`) to 2099. If that fails, or at the end of 2099, turn the year back to 2027 and check every
timestamp in the save (visits, letters, archive).
*Done:* two automated years; the four holidays run, no tournament, weeds as after single days; a tested answer on 2099 and
on the turn back.

**O2 Instant construction.** Needs S1, H2. The base for O3, O4, O8 and S13.
Trace what `DayChange.apply` does for structures and find the smallest call that completes one. Cover bridges, inclines,
building moves, shops and house upgrades. Funding is `SaveLand.PublicWorksLoan`. Choose between completing in place and
reloading the island without a new day; reloading is acceptable. Lift one-per-day limits. Offer
`construct.finish(index)`.
*Done:* five bridges and three moves in one day, no duplicate or ghost after reload.

**O3 Bridge and incline limit.** Needs O2.
Lift the limits behind `QueryBridgeNum` and `QuerySlopeNum`. The hard stop is `SaveMainFieldStructure.StructureList[47]`;
show the remaining slots (D4). Check other fixed arrays (map, collision, models) for lower limits. A larger list is only
a written assessment.
*Done:* 15 bridges and 15 inclines, or a proven lower limit with its cause.

**O4 Residents and tourists.** Needs O2, S12.
Immediate move-in: camp guest or hotel visitor (`SaveHotelVisitors`) to `MoveInAnimal`, then a house on a chosen plot.
Convert a visitor by its character id; do not copy the visitor record. With 10 residents, offer whom to replace. Per D2,
let up to 8 guests wander. Then research more than 10 without touching the save's layout: extra residents kept in
`game.data` and shown as guests are. Never enlarge `Animal[10]` or `HouseList[10]` in the save.
*Done:* two move-ins in one day, a tourist becomes a resident, all normal after three days.

**O5 Overview and batch terrain.** Needs O6's findings.
A top-down editor: free camera, cell cursor, rectangle and brush selection, then raise, lower, water, path, clear, copy,
move. Terrain is `LandMakingMap.Map[96][112]` (parts, variation, angle, `CliffLevel`); items are the two item layers;
paths may also use `MyDesignMap[96][144]`. Work on a copy, check the game's rules (cliff support, water edges, doors,
characters), then apply and redraw.
Undo and redo: one step per batch, on a button each, plus a history menu to jump back several steps. At least 20 steps;
each keeps the old cells and items, so nothing is lost. Cleared on a new day or on leaving the editor.
*Done:* a 20 by 20 area changed, undone and redone; walkable, correct after reload, no one trapped.

**O6 Island decorating.** Needs S1. Start with a spike.
Find out if `FtrEditLayout` can run on the main island. Its states include multiSelect, multiDrag, copyEditObj, fence and
landMaking. The add-on's garden editor probably uses them (guess), in a 16 by 16 area. If it runs: remove area limits,
give it a moving camera and storage. If not: build on `placeFurniture` and `removeFurniture` with an own cursor, sharing
code with O5.
*Done:* on the island, select ten items, move, rotate, copy and store them, as in the add-on.

**O7 Edit every home.** Needs O2, O6, B3.
Open decorating in villager homes, inside and out, any time. Start from the add-on's remodelling (`NpcEditRoom`,
`NpcHouseEdit*` and `StructureTranscriptNpcHouseCustom`). Exterior: `Wall`, `Roof`, `Door` ids and `StructureHouse*Param`.
Other players' homes per D14. Villagers must still find their bed, seat and door.
*Done:* three villager homes changed in and out, kept after reload, owner behaves normally.

**O8 Homes for Isabelle and the twins.** Needs O2, O7.
Use two unused `PlayerHouseList` slots, from the last down, never the villagers' `HouseList`; refuse when real players own them. No player is attached: check
every reader of an ownerless house (mail, upgrades, Happy Home Academy, loan). Then add the characters: inside in the
evening, at work as before by day. The home comes first; the characters living in it are a second step.
*Done:* two editable homes, their owners inside at night, a new real player can still move in.

**O9 Move plaza and airport.** Needs O2. Research spike, then go or no-go.
Plaza: `EventPlazaLeftUpX` and `EventPlazaLeftUpZ`, its structure entry, ground, paths, villager gathering points.
Airport: probably part of the coast (`SaveOutsideField`, guess), so perhaps only possible by swapping coast tiles. Check
arrivals, the flight scenes and visitors.
*Done:* a report with a working demonstration, or the exact reason it cannot work.

**O10 Split screen in one instance.** Needs S0. Go or no-go after each step.
1. **Second view.** `runtime/src/nvn/nvn_temporal.cpp` already hooks `sead::LookAtCamera::doUpdateMatrix` (main+37e4634),
   and the port sees every frame it presents. Show player 1 on even frames and player 2 on odd ones: replace the world
   camera's position and target, keep the last picture of each, and put them side by side. The game draws one view per
   frame, so each half gets half the frame rate: in the 120 fps game that is 60 a second for each player.
2. **What each view shows.** Check objects hidden outside player 1's view, shadows, and world loading around player 2.
   Turn off temporal anti-aliasing and frame generation, which mix consecutive frames.
3. **Free player 2.** Find what pulls the second player back when off screen, and what limits their actions as follower.
   Without this the second camera is of no use, so find it before polishing step 1.
4. **Split and join.** One picture while the players are near, two beyond a distance, with a margin against flicker. Each
   camera needs its own follow logic. Menus and conversations: decide per page whether they fill a half or the screen.
   Start with outdoors only; one player entering a building takes both along.
5. **60 fps each**, only if 1 to 4 work. Raising the logic to 120 updates a second does work, with a SpeedFix made for 120:
   `video.frame_rate = 120` sets `NX_DISPLAY_HZ=120` and needs the files of `mods/speedfix120`. The two cameras take turns,
   so each player gets 60 pictures a second. Measure first on the target PC: draw time per view must stay under about 8 ms,
   on the CPU too. Shadow maps may be shareable between views; the rest is drawn twice.
6. **Buildings.** First version: players enter and leave together (D19). Ask the other player first, and bring them along
   from anywhere on the island. Separate places are O11.
Fallback if step 2 or 3 fails: two copies through local play (`docs/LOCAL_PLAY.md`).
*Done:* two players on opposite sides of the island, each fully visible and in control, for 30 minutes.

**O12 Timmy and Tommy at home when the shop is closed.** Needs O8 (their home) and O1 (the clock). Go or no-go after step 1.
*For the player:* Nook's Cranny closes at 22:00 and opens at 8:00. In between, the twins are in their home: walk in, find
both there, talk to them. In the morning they are behind the counter again.

Known (read in the game's files, 3.0.3):
- *Hours.* The table at main+0x407fb5a, entry 0, has Nook's Cranny open from 8 to 22. `clock.luau` now sets its `always`
  byte (setting `clock_shops`, D7), so today there are no off hours. In the 20-minute day, closed is about 6 minutes real time.
- *Characters.* Timmy and Tommy are `rcm` and `rct` (which is which: guess). Each has one flow for the shop
  (`AI_NPC_Rcm_Shop`, `AI_NPC_Rct_Shop`) and one for elsewhere (`AI_NPC_Rcm`, `AI_NPC_Rct`). Outside the shop `rct` waits in
  place, except in the stage `cField`, where he uses `cBlockWander`, a state villagers also use indoors.
- *Making them.* The event action at 0xbb0e60 makes any character at a place, through 0x201d110. Read, never run by us.
- *Precedent.* Villagers do visit player houses (stage check `cVisitPHouse`, flow `AI_NPC_Quest_VisitP`): characters can
  stand and move there. Whether special characters can use that path is not known.
- *Talk.* `SNPC_rcm` `Root` goes by the shop's level into the ordinary shop conversation. Unchanged, they would sell at home.

Steps:
1. **Spike.** On a copy of the snapshot `special_homes`, enter player house 6 and make `rcm` there with 0x201d110, then
   `rct`. If it crashes or nobody shows, trace its two callers (0xbb1414, 0x201ede4) and how a visiting villager is made.
   *Go:* both stand there, and leaving and entering ten times gives neither a crash nor a double. *No-go:* report why.
2. **When.** One function `isHome()`: the home stands, the shop is built, and it is closed by the game's own answer
   (reader 0xfafca8), not by a second copy of the hours. Before the shop is built they work in Resident Services: not home.
   While `twins_home` is on and the home stands, entry 0 of the table gets its own `always` back. The Able Sisters stay as set.
3. **Where.** Two free floor cells in the first room, away from the door and reachable; none free: nobody shows, no error.
   Decided when the house loads. If the shop opens while the player is inside, they stay until the player leaves. Take them
   out while the room is being decorated.
4. **What they do.** Stand and look at the player first. Then wandering (`cBlockWander`). Sleep after midnight only if they
   have the animation.
5. **What they say.** A few short lines of our own, one finishing the other's, by the hour and by whether the player
   decorated since. No selling. Our own text only, none of the game's.

Rules: setting `twins_home`, on by default. Nothing in the save: without the mod the home is empty, as now. Not online.
Moving or taking away the home needs no extra step. If an event has them elsewhere that evening, the event wins.

Decided (D20): Nook's Cranny closes at night while the twins have a home. The phone's Catalog and Turnips stay open.

Test: enter at 21:50, 22:10, 3:00 and 8:10; be in the shop at 22:00 and in the home at 8:00; a full room; decorating
with them there; two players; save, quit, restart in the home; the setting off; no home; the save without the mod.
Out of scope: walking between shop and home, Isabelle (O13).
*Done:* five nights in a row both are home while the shop is closed, and never in two places; they talk without selling; the
shop works every morning; nothing of it is in the save.

**O13 Isabelle at home at night.** Needs O8 (the home) and O12 (how the twins do it).
*For the player:* from 21:00 to 6:00 Isabelle is at home, in pyjamas. Resident Services stays open with Tom Nook. Stand at the
telephone on Isabelle's empty desk there and you are asked whether to call; on yes the room fades, and Isabelle is at the desk,
in pyjamas, with everything that desk does. Who sits down at the desk is told about the telephone: the game lets no question open
for a player who sits. When you leave, Isabelle goes home again.

Tried in the game before this was written (3.0.3):
- The office places Isabelle with one call of the actor maker (0x6402e0, `sza/AIC:Special/AIF:AI_NPC_Sza`, stage `IdrOffice01`).
  Left out, the room loads and Tom Nook works as always.
- A stage change to the same room (`homes_game.go`) places both again, with the game's own fade. That is the call.
- Outfits are rows of `NpcSpClothSetParam` (0 summer, 1 winter). The game has no pyjamas for Isabelle, and the players' pyjama
  tops have no model that fits: nothing is worn then. The players' loungewear shirt and shorts fit, and so do the bordered
  sandals. The lace shorts do not show, and there is no nightcap among the user's items.

Holes and what is done about each:

| Hole | Answer |
|---|---|
| The outfit rows are also read for the morning announcement and for events | Which clothes is decided at each making of Isabelle, never left changed |
| Isabelle works at the countdown (31 December) and at fireworks | The event wins: with an Isabelle outdoors, nobody is at home and the office is the game's own |
| Tom Nook introduces Isabelle on the first visit, and starts the island evaluation with Isabelle beside them | At the desk also at night until the introduction is behind every player who is there, and the evaluation behind the one who founded the island: the game has that scene for no one else |
| Resident Services is still a tent, so Isabelle is not on the island | At home only once the game says Isabelle was heard by anyone (`SzaTaled1stTimeAnyPlayer`) |
| No home was built, or it was taken away | At the desk day and night, as in the game |
| 21:00 or 6:00 passes with the player inside | Nothing changes until the player leaves, as with the twins |
| Called, and at home at the same time | Not possible to see: the call lasts until the player leaves the office |
| The day begins at 5:00, home lasts until 6:00 | The announcement is a scene of its own and does not ask who is where |
| The player says no | Not asked again before coming back to the telephone |
| Two features change what characters at home say and do | One file for both, `at_home.luau`; the twins and Isabelle only say who, when and what |
| Online | The game's own office, as the mod is not active |

Settings: `isabelle_home` and `isabelle_pajamas`, both on. Nothing in the save.
Out of scope: the walk between home and office, seeing Isabelle arrive through the door, sleeping in a bed.
Test: enter home and office at 20:50, 21:10, 3:00 and 6:10; call, use the desk, leave, go home; say no; New Year's Eve; first
visit; the announcement in day clothes; decorating with Isabelle there; no home; settings off; the twins as before.

**O11 One inside, one outside.** Needs O10. The user gave the go for the study on 25 December 2026. First a study that ends in go or
no-go; nothing is built before the user has seen its result.
*For the player:* in split screen either player goes through any door alone. The other stays where they are and plays on. Inside,
one can do all that one can do there alone: storage, decorating, buying, talking. Each one's menus are in their own half.

Decided by the user:

| Question | Answer |
|---|---|
| Which buildings | All, or it is not worth doing. So the hardest is looked at first |
| What the one inside can do | Storage and decorating too, for either player: player 2 needs pockets of their own |
| A menu or a conversation of one | The other plays on. After walking in works |
| If one running game cannot do it | Report the reasons and stop. No linked copies, no taking turns |

Known (3.0.3): `stageName` is one global (0x54cdaf8) with 43 direct uses in the code, each perhaps behind a function that many call.
`FieldItemMgr` (0x509d040) has one `field`, the island's or the room's; 176 uses. A door replaces the whole place. The views
of O10 take turns, one a frame. In couch co-op a follower has no pockets and no phone, and the game takes everybody along at a door.

The study, in this order. Each step can end it:
1. **What a place is.** What a stage change tears down and makes: heaps, managers, actors, collision, scripts, staff, sound, light.
   Who reads the two globals: sorted into "about this player", "about the island", "drawing", "does not matter".
2. **Can two exist?** Compare the ways, for the hardest first (Nook's Cranny, the museum, Resident Services), then homes:
   a. the room as actors far outside the loaded island; b. two whole places in memory, with the globals and managers
   switched at each turn; c. any better one that is found. For each: what breaks, memory, time in a frame of 8.3 ms.
3. **The smallest proof** of the best way, in a throwaway copy: both places loaded, both drawn in turns, a player walking in each.
4. **Player 2 as a full player.** What makes them a follower, and whether pockets, phone, storage and decorating can work for them.
5. **Two halves with menus.** Whether menus, conversations and scripts can run for one player while the other moves.

Holes in the experience, with what is proposed. The study says whether each can be had:

| Hole | Proposed |
|---|---|
| Both go into the same building | Both are in the same room, together as today |
| One comes out while the other is far away | They come out at the door, and the views stay apart |
| Both decorate, or one decorates the home the other stands in | One at a time in one place; the second is told so |
| Both use one storage | One at a time |
| Both talk to the same character, or one is needed in two places (Isabelle, the twins, a villager at home) | A character is in one place only, with the player who came first |
| Bells and items bought or moved in both places at once | Each has pockets of their own; storage and the island change one after the other |
| Saving, and leaving the game, with players apart | The save is of the island and both players; next time both start outdoors |
| 5:00 and the announcement, holidays, a shop closing with someone in it | Both are brought together for the announcement; a shop waits, as with one player |
| The clock stands still in menus and while decorating | Only while both are in one |
| Light, rain, music and sounds of two places | Light and weather by view; music of the main player's place, sounds of both |
| One leaves the party, or a controller goes off | The one who stays goes on; a follower who comes back starts next to them |
| Flights, visitors, online | Never apart: the feature is off |
| A third and fourth player | Not in the first version: they stay with the main player |
| Something goes wrong while apart | Never a damaged save: the save is copied before the first door of a session |

*The study is done* with `docs/island_plus/TWO_PLACES.md`: go or no-go for all buildings, the evidence (addresses, what was run and
seen), the answer for each hole, the parts to build in order with what can go wrong in each, and what is still not known.
*The feature is done* when two players spend 30 minutes apart, through every kind of building, at 120 frames a second, and the
save is intact.
