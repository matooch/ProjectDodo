# Island Plus: plan

"Island Plus" is a working name for one mod that holds every requested change. The implementation briefs are in
[BRIEFS.md](BRIEFS.md). Names and addresses come from the repo's 3.0.3 type maps, and what a function does is often
inferred from its name. What has been tried in the running game is written in [DECORATING.md](DECORATING.md),
[HOMES.md](HOMES.md), [PLAZA_AIRPORT.md](PLAZA_AIRPORT.md) and [SPLIT_SCREEN.md](SPLIT_SCREEN.md). Section 9 lists what
is written. A mod of its own for farming and production is proposed in [PRODUCTION.md](PRODUCTION.md); player 2 as a full
player goes on with two places at once, on the branch `ip/two-places`.

## 1. Blockers

All four are solved, so the features are written and tried in the running game.

| | Blocker | What was needed | State |
|---|---|---|---|
| B1 | The update in the game folder was title version 28, a 2.0.x build. The port refuses anything but 3.0.3. | Update 3.0.3 for your copy | Solved: the game folder runs 3.0.3 |
| B2 | The game was still packed (two `.nsp`). The port only reads extracted files and never uses keys. | `exefs/` and `romfs/`, extracted with your emulator's Extract Data feature, 3.0.3 applied | Solved: the extracted files are in the folder, and the port reads them |
| B3 | There was no Happy Home Paradise package in the folder. | Your own copy of the add-on, extracted as `aoc/` | Solved: the add-on is in the folder |
| B4 | `cmake` and `cargo` were not installed on this PC. | Install both | Solved: both are installed |

## 2. How it is built

- **A Luau mod** in `mods/island_plus/`, one file per feature, each with its own on/off setting. Most requests fit here.
- **Small C++ changes** in the port where Luau cannot reach (the clock). Rendering work only for true split screen.
- **No game files in the repo**, which is public. Extracted tables stay in the git-ignored `private/`.
- **Day gate:** nothing acts until the island's second day. Then a one-time "Island Setup" screen opens.

## 3. Every request, checked

Difficulty: **E** easy, **M** medium, **H** hard, **R** research first, may not be possible as asked.

| # | Request | | Finding | Brief |
|---|---|---|---|---|
| 1 | Day 1 unchanged, all applies on day 2 | E | Needs a gate on the save's day. Conflicts with fruit and building position, see D1 | S1 |
| 2 | All skills and tools unlocked, purchasable | M | Player and island event flags. Exact flag names need the extracted tables | S2 |
| 3 | All permits and Island Designer at once | M | As above. No permit names are mapped in the repo yet | S2 |
| 4 | All add-on items unlocked | M | Needs B3 | S5 |
| 5 | All items, all colours, purchasable | M | Catalogue bits exist per item (15,008) and per variant (16,000). The game's catalogue cannot order everything, so this needs its own shop app | S5 |
| 6 | Tools unbreakable | E | `ItemOutfitInfo.BreakDamage`; a community mod already edits this column | S3 |
| 7 | Multi-item crafting | E/M | 3.0.3 already has multi-craft states in `WorkCraftInfoSeq` | S10 |
| 8 | Orders arrive immediately | M | Pending orders sit in named lists (`SavePostingReserveList`) | S6 |
| 9 | Bulk buy Nook Miles Tickets | E | `Miles.pay` and `give` are known; own screen | S9 |
| 10 | Able Sisters: buy several items | M | `ShopBuyTailorSeq.checkOut` is known. No basket exists | S14 |
| 11 | Turnips daily, bigger rewards | M | Price array and pattern are in `SaveShopKabu`. Buying on any day and spoilage are not mapped | S7 |
| 12 | Starter capital or loans | E | Bells and house loan fields known; own bank screen | S8 |
| 13 | A day takes 20 minutes, 70% of it daytime | M | The port has a constant clock speed. Needs a speed that follows a curve, see section 4 | S4 |
| 14 | Year of 20 days, 5 per season, 4 holidays | H | Done by jumping between 20 chosen dates, see section 4 | O1 |
| 15 | Bridges, inclines and moves finish at once | H | Finishing is part of the overnight step (`DayChange.apply`) | O2 |
| 16 | No bridge or incline limit | R | The save holds **47 structures in total**, houses and shops included | O3 |
| 17 | Move everything | H | Normal buildings: yes. Plaza and airport: row 18 | O2, O9 |
| 18 | Move city hall and airport | R | The plaza moves and stays after save, quit and restart. The airport's ground is the coast's, so it cannot yet ([PLAZA_AIRPORT.md](PLAZA_AIRPORT.md)) | O9 |
| 19 | Recolour airport | E | `SaveLand.AirportThemeColor`, one byte | S11 |
| 20 | Choose starter fruit | E/M | `SaveFg.SpecialityFruit`; existing trees must be converted too | S11 |
| 21 | Choose campsite guest, list of all characters, no amiibo, arrives at once | M | Camp save fields and `SetAmiiboCamperNPC` known; no amiibo data needed | S12 |
| 22 | Tell villagers to leave | M | Move-out fields and events are known | S13 |
| 23 | Invite tourists to live here | H | Hotel guests are stored apart from residents and must be converted | O4 |
| 24 | No villager limit, or a raised one | R | The save has **10** villager and 10 villager house slots | O4 |
| 25 | Edit everyone's house, inside and out | H | Villager homes are stored differently from yours (36 furniture entries plus an edit room) | O7 |
| 26 | Isabelle has an editable home | H | The save has 8 *player* houses. An unused one can be hers | O8 |
| 27 | Timmy and Tommy have an editable home | H | As above, a second unused slot | O8 |
| 28 | Multi-select and batch edit terrain, overview | H | Terrain is a 96 by 112 grid in the save. Needs its own top-down editor | O5 |
| 29 | Island decorating like Happy Home Paradise | H | The game's own editor does not run outdoors. Our own editor does it, as the terrain editor does (section 9, and [DECORATING.md](DECORATING.md)) | O6 |
| 30 | Split screen when players are apart, same instance | R | One game camera. The port already hooks the function that makes its matrix, which allows a second view by alternating frames | O10 |
| 31 | One button puts everything except tools into storage, at home, at the shed and similar | E | `Storage.put`, `Storage.freeSlots`, the pockets' items and each item's tool kind are all mapped | S16 |
| 32 | Redd here every day with new art | M | His shop events (`Fox...`) and the week's visitor schedule are mapped | S17 |
| 33 | 60 fps for each player | R | The logic runs at 120 updates a second with a SpeedFix made for 120, so the two cameras take turns and each player gets 60 a second ([SPLIT_SCREEN.md](SPLIT_SCREEN.md)) | O10 |
| 34 | One player indoors while the other is outside | R | **In study.** The game keeps one current place, and a door replaces it. Go or no-go comes first | O11 |

## 4. Time

### The 20-minute day

Daytime is 6:00 to 19:00 and gets 14 of the 20 minutes; night gets 6. The clock changes speed smoothly, slowest at 12:30
and fastest at 0:30, so there is no visible jump:

`speed(h) = 72 / (1 + 0.5 * cos(2 * pi * (h - 12.5) / 24))`

That is 48x at midday and 144x after midnight. Calculated, not yet measured: 13.99 minutes of daytime. An evening event
such as Halloween (17:00 to 24:00) lasts about 4.5 minutes.

### The 20-day year

The game only knows real dates, so the mod plays 20 of them and jumps over the rest. All 12 months appear, so every
fish, insect and seasonal material stays obtainable (northern hemisphere; the south keeps the dates, seasons swap):

| Season | Days |
|---|---|
| Spring | Mar 12, Apr 3 (cherry blossom), Apr 20, May 10, May 25 |
| Summer | Jun 10, Jul 5, Jul 18, Aug 10, Aug 18 |
| Autumn | Sep 10, Oct 5, **Oct 31 Halloween**, Nov 10, Nov 20 (maple leaves) |
| Winter | Dec 12, **Dec 24 Toy Day**, **Jan 1 New Year's Day**, Jan 20, **Feb 14 Valentine's** |

The dates avoid the northern tournament Saturdays. Other events are also switched off, for the south and movable feasts.

## 5. Gaps in the list

1. **2060 looks like a soft limit.** The save and clock keep the year in 16 bits, and the 2060 end found so far is in the
   port's date picker and in per-year dates of events. Those are mostly movable events, which are switched off. So O1
   first tries running to 2099: about 487 hours of play from 2026, against 227 to 2060. If something breaks, it tests
   turning the year back. The game does have a
   date check ("The system is set to a date outside the supported range", noted in `hle_time.cpp`); its limit is unknown.
2. **Jumping looks like weeks of absence**: weeds, cockroaches, rotten turnips. O1 makes each jump count as one day.
3. **Every new day reloads the island**, now every 20 minutes, with the morning announcement. Skip it by default.
4. **Short opening hours.** Nook's Cranny would be open about 14 minutes a day. Shops should never close.
5. **Birthdays** mostly fall on skipped dates. Move each to the nearest played day.
6. **Things that count days** speed up in real time: trees, flowers, visitors, friendship, house upgrades.
7. **The 47 structures are shared.** More bridges means fewer houses. A full island is already close to 47 (estimate).
8. **Batch editing has undo and redo**, on a button and as a history menu (O5), and must refuse to bury players, villagers or doors.
9. **Isabelle's and the twins' homes take no villager slots.** They use two of the eight *player* houses, so all 10
   villager homes stay, and up to six people can live on the island.
10. **Unlocking everything removes the game's progression** in one moment. Each feature therefore has its own switch.
11. **Online play:** an altered island could break other people's. The mod turns itself off for online sessions.
12. **Saves:** back up before first use, and define what happens when the mod is removed.

## 6. Decisions

The suggestion is what the briefs assume unless you say otherwise.

D1, D2 and D4 are confirmed. D20 is decided. D3 and D19 are decided: one instance, one shared island. The rest stand as suggested.

| | Decision | Suggestion | Alternative |
|---|---|---|---|
| D1 | Fruit, plaza and airport are set on day 1, which should stay the same | Choose them on day 2 in Island Setup; fruit trees convert | Ask before day 1 |
| D2 | Villager limit | **Confirmed:** 10 residents plus up to 8 wandering guests. More only if O4 finds a safe way | |
| D3 | Split screen | **Decided:** one running game with a second camera (O10) | Two copies side by side, only if O10 fails |
| D4 | Bridge and incline limit | **Confirmed:** a safe number, aiming for 15 of each, within the 47 total | |
| D5 | Clock while decorating, in menus and in conversations | Paused | Always running |
| D6 | Clock while the game is closed | Stopped | Runs at normal speed (today's behaviour) |
| D7 | Shops | Always open | Normal hours |
| D8 | Twins' home | One shared home | One each; five human residents at most |
| D9 | Starter money | 500,000 bells once | Other amount, or none |
| D10 | Loans | Up to 5,000,000, flat 10% fee, repay any time | Interest per season |
| D11 | Turnips | Buy at 90 to 110. Sell: 60% of days 50 to 200, 30% 200 to 400, 10% 400 to 650. No spoiling | Spoil after one season |
| D12 | Items with no price | Sell value x 4. Internal and broken items hidden | All free |
| D13 | Leaving villager | Gone at once, after a confirmation | Boxes up, leaves next day |
| D14 | Other human players' houses editable | Yes, with a switch | Villagers only |
| D15 | Multi-item crafting | Large quantities of one item, then a queue of different items | Quantities only |
| D16 | Other events | Off, including Bunny Day, Festivale and Turkey Day. K.K. Slider stays | Keep more |
| D17 | Hemisphere | Follows the save | |
| D18 | Redd | Beside the day's normal visitor. Fakes stay, at least one genuine piece the museum lacks each day | Genuine art only |
| D19 | If one game cannot hold two places | **Decided:** one shared island. Both players are full residents. They enter buildings together | Linked copies, only if the second camera itself fails |
| D20 | Nook's Cranny while the twins have a home | Decided: closed from 22:00 to 8:00, the twins are at home then | Never closed, the twins never home |
| D21 | Isabelle at night | Decided: at home from 21:00 to 6:00 once there is a home; Resident Services stays open, and Isabelle can be called there | Always at the desk |
| D22 | One inside, one outside | Decided: every building or none; storage and decorating for both players; menus of one do not stop the other | Going in together, as now (also if the study says no) |

## 7. Order of work

| Phase | Content | Done when |
|---|---|---|
| 0 | Blockers, build (S0), table atlas (H1 to H4) | Unmodded game runs, all flag names known |
| 1 | S1, then S2, S3, S4, S9, S11 | Day 2 unlocks everything, a day takes 20 minutes |
| 2 | S5 to S8, S10, S12 to S14, S16, S17 | Shops, money, crafting and villagers work |
| 3 | O1, O2, then O3, O4 | Calendar and instant building survive two full years |
| 4 | O6, then O5, O7, O8 | Decorating works on the island and in every home |
| 5 | O9, O10 | Go or no-go after a short research spike each. O10's first step can start right after phase 0 |
| 6 | S15 | Full playthrough, clean install and removal |

S1 comes before all other mod briefs. Within a phase, briefs marked parallel in BRIEFS.md can run at the same time.

## 8. Who does what

- **Haiku** (H1 to H4): read extracted tables and texts, write lists. Never designs or edits the mod.
- **Sonnet** (S0 to S17): features with known hooks and a clear test.
- **Opus** (O1 to O11; O11 starts with a study): save structure, day change, editors, rendering. Also reviews every brief that writes to the save.

## 9. State

One file per feature in `mods/island_plus/features`, each with its own setting. 43 of the 44 are written; each line below
is what the file says of itself.

| File | What it is |
|---|---|
| `bank.luau` | The bank (S8): starter bells once, and loans (D9, D10), in a phone app. The ledger is the mod's own, not the house's loan |
| `calendar.luau` | A year of 20 days, five in each season: at 5 AM the island goes to the next of them. The four holidays stay, birthdays do, each night counts as one |
| `camper.luau` | Choose who is at the campsite, from every villager, without amiibo. An app in the NookPhone; the tent goes up at once |
| `catalog.luau` | A phone app that sells every item in every colour: categories, search, variants and a quantity |
| `catalog_index.luau` | The catalog's list of what there is to buy, built from the game's tables, a few milliseconds a frame |
| `catalog_buy.luau` | Handing items over (the pockets first, then the home's storage) and paying for what arrived. Shared with orders |
| `clock.luau` | A day in 20 minutes, 14 of them daytime. The island's time is the mod's (`game.clock`), kept with the save, still while the game is closed, in menus, conversations and decorating; shops never close |
| `construction.luau` | Building without waiting for tomorrow (O2), by the game's own overnight steps for that one entry, then the island loaded again the same day |
| `crafting.luau` | Craft many at once, and several things in one go, from the workbench's list of recipes. Materials from the pockets, then the storage |
| `decorating.luau` | The overview editor of what lies and stands on the island (O6): select many things on a map from above, then move, turn, copy or store them at once. Each batch is one step to undo |
| `decorating_edit.luau` | The decorating editor's rules: which things a selection takes, turning a group, and whether a group fits. Pure |
| `decorating_game.luau` | The things on the island's ground in the running game: reading them, and taking away and putting down many at once, through the game's own functions |
| `gamedate.luau` | The game's date, whose day begins at 5 in the morning. Not a feature: `main.luau` does not load it |
| `guests.luau` | Guests who walk about by day without a house, up to eight beside the ten residents. The game's own hotel guests, shown before its hotel is open |
| `homes.luau` | Edit every villager's home, inside and outside, at any time (O7): an app in the NookPhone, and what was decided stands at once |
| `homes_game.luau` | Opens the game's own remodelling of a villager's home for any villager, comes back to where the player stood, and moves in what the game would move in overnight |
| `island_look.luau` | The island's looks, chosen in Island Setup (S11): the airport's colour and the native fruit, kept in `game.data` and written as the island loads |
| `island_setup.luau` | The Island Setup screen: what the features have to be chosen once. Opens by itself the first time Island Plus acts, and again from the phone |
| `land_write.luau` | Writes into the island's own save while it runs, and tells the game what changed, as the game's own code does |
| `money.luau` | The money maths of the bank, the turnip market and Redd's offer. Nothing of the game in it, so a test runs it with a plain `luau`. Not a feature |
| `moveout.luau` | Ask a villager to leave: the island is loaded again and they are gone, with the island's memory of them kept and the plot free. An app in the NookPhone |
| `orders.luau` | What was ordered for the next day arrives at once: Nook Shopping's orders, the Nook Miles items sent by mail and the hotel's catalog |
| `personal.luau` | Writes into a resident's own save while it runs, and tells the game what changed |
| `redd.luau` | Redd every day (S17, D18): his four artworks refilled from what the museum lacks each new day. `redd_visit` is off, and the file says why |
| `residents.luau` | Any villager moves in at once, while fewer than ten live here, or stays as a guest: a phone app |
| `storage.luau` | Put all away (S16): one button moves everything in the pockets into storage, tools staying. Inside your own home it opens from anywhere |
| `structures.luau` | More bridges and inclines (O3): the resident's office stops at 8 (10 with the licence) of each; here the limit is the player's |
| `tailor.luau` | A basket in the Able Sisters' fitting room: add what is tried on, then pay for all of it at once |
| `terrain.luau` | The overview editor of the island's terrain (O5): a map from above to select cells on and raise, lower, water, pave, clear, copy or move them at once. Undo and redo |
| `terrain_edit.luau` | Changes to many cells at once, kept within the game's rules. Pure: it works on a copy and says what changed |
| `terrain_game.luau` | The island's terrain in the running game: what is there, what may be changed, and changing it while it shows, with the game's own function |
| `terrain_history.luau` | Undo and redo, one step per batch, for the terrain and the decorating editor. Pure |
| `terrain_map.luau` | A map from above to edit on, for the terrain and the decorating editor: cells with a cursor, a selection and what is about to be put down |
| `terrain_live.luau` | The island itself as their picture: the camera from above, and where on the screen a cell is |
| `terrain_mesh.luau` | Few rectangles for many cells of the same colour, to draw a map with. Pure |
| `terrain_select.luau` | Which cells of a map are selected. Pure |
| `terrain_shapes.luau` | Which piece of river, cliff or path a cell needs, from its neighbours. Nothing here asks the game |
| `terrain_tiles.luau` | From what a cell is to the pieces the game draws, and back. Nothing here asks the game |
| `tickets.luau` | Nook Miles Tickets in bulk (S9): a phone app that buys as many as there are Miles and room for |
| `tools.luau` | Unbreakable tools (S3): using a tool no longer wears it |
| `turnips.luau` | The turnip market every day (S7, D11): new prices each day, bought in a phone app any day, and they do not spoil |
| `unlocks.luau` | Unlocks (S2): from day 2 every resident has the recipes, the tool ring, full pockets and the permits. Only "you may" flags are set |
| `villager_picker.luau` | One screen to choose a villager, for the campsite and for saying goodbye: every villager with icon, name, species and personality |
| `when_free.luau` | What camper and moveout do waits until the player is free, then loads the island again where they stand |
| `wardrobe.luau`, `wardrobe_game.luau` | What villagers wear: the app, and the game's side of it |
| `fish.luau`, `fish_text.luau` | So many of a fish in a year, and a catch without its joke |
| `special_homes.luau` | Homes for Isabelle and the twins: build, decorate, outside, move, take away. |
| `at_home.luau`, `at_home_rules.luau` | Characters of the game in those homes: makes them, has them walk and say our lines; the second is where they stand and what they say, without the game |
| `twins_home.luau` | Timmy and Tommy are in theirs while Nook's Cranny is closed (O12) |
| `isabelle_home.luau` | Isabelle is in theirs from 21:00 to 6:00, in pajamas, and can be called to the office (O13) |

## Asked for on 2026-12-25, not begun

- **The second player plays their own game.** In party play they get their own pockets (now what they pick up goes to the recycle box in
  Resident Services), their own conversations, shops and progress, as if each played their own game, at the same time on the same island.
  Part of two places at once, so on `ip/two-places`. To be found out first: what ties pockets, talks and menus to the leader.
- **A production economy** (to consider; a design comes first). The island is laid out for farming and crafting to sell: crops become goods,
  goods become other goods, on a scale like Stardew Valley's. Seeds are bought in the store and grow only in their season. Villagers can
  perhaps be taken on for tasks: watering, picking.
