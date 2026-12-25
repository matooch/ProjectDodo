# One inside, one outside: result of the study (O11)

**Go for all buildings, but only as far as a second gate: parts 1 to 4 below. The way works in short runs; it is not yet stable.**
The game held the island and each kind of building at once, in one process, both drawn at 120 frames a second in all.
In the probe it also hung after about two minutes, had no sound, and crashed when one place loaded while the other ran.
None of these is known to be impossible to solve. If one of the first four parts fails, the answer becomes no-go.

One thing the user must judge: this is one running program, but it holds **two whole states of the game** and swaps them each
frame. It is not two linked copies talking to each other, yet it is not one island with a room open in it either.

All addresses are main 3.0.3. "Seen" was run and looked at; "read" is from code; "guess" is neither.
The probes were in a throwaway copy of the runtime and are not in this branch. Only copies of test saves were used.

## What a place is

Seen, by walking the heaps and comparing memory:
- One `SceneMgr` with one `Scene` heap of 580 MB. A stage change empties and refills it.
- The managers live on outside it, but each holds one place: field, collision, structures, furniture, conversation scripts.
  There is one resident set of menu pages.
- Between the island and Nook's Cranny, 104,730 memory pages (409 MB) differ. In the game's own data 968 words in 260 groups differ.
  Two moments on the same island differ in 3,567 pages (14 MB).

Read: a stage change (0x2817ecc) goes through one global state (0x54c10d0). `stageName` (0x54cdaf8) has 43 direct uses,
the field of `FieldItemMgr` (0x509d040, +0x1f8) has 176.

## The ways compared

| Way | Result |
|---|---|
| a. The room as actors far out on the island | Not tried. Read: every use of the one stage name and the one field would need an answer per player, and staff scripts belong to a stage. Nothing found makes it better than c for "all buildings" |
| b. Two places, with chosen globals and managers switched | Dropped. The differing words are spread over 260 groups and lead into most heaps; missing one is a crash (guess: never finished) |
| **c. The whole state twice, swapped each frame** | **Best.** Nobody has to know which global belongs to what. The memory is not copied: the two copies change address (`mremap`) |

How c works in the probe: at a door the state is copied once. From then on, at the end of each frame, the game's threads are
brought to rest, the memory of the two places changes address, and the graphics objects and threads of the other place take over.

## What was run and seen

| Run | Seen |
|---|---|
| Island and Nook's Cranny, a turn each frame | Both halves right. One controller walked on the island, the other in the shop, at the same time |
| Menus | Pockets open in the shop while the island's player walked; then the phone open on the island and the pockets still open in the shop |
| Talk | A shop conversation open in one half with the island drawn in the other |
| Museum entrance (`IdrMuseumEnt00`, the tent of the early game) | Drawn next to the island, 10 seconds or more |
| Resident Services (`IdrOffice01`) | Same, with a conversation |
| Able Sisters (`IdrTailor`, save `late`) | Same, with a conversation |
| A resident's home and a villager's home (`PlayerHouse6`, `NpcHouse0`) | Loaded and ran, but the test put the player outside the walls, so little of the room was in view |
| One save for both places | With the `Save` heap left out of the swap, items given on the island were in the pockets of the player in the shop |

Not run: anything bought, stored or decorated while apart; the finished museum and its wings; upper floors and cellars; saving
while apart. In all runs both places had the **same resident** as main player, with one controller each. Two residents were not tried.

### Time (RTX 3090, 120 fps game, island and Nook's Cranny)

- 120.0 turns a second, so 60 pictures a second for each player, for about two minutes until the hang below.
- A turn cost about 0.95 ms (memory 0.8, graphics objects 0.14), the worst 5.2 ms. The game itself took 4.0 ms at first, 5.5 later.
- The Able Sisters were slower: 73 turns a second, with 6.8 ms for graphics objects. One reading, just after the start;
  whether it settles is not known.
- On the built-in Radeon it held the 30 of the 30 fps game.
- Read, not tried: each place gets 60 of the 120 updates, so each needs the game speed made for 60. With the 120 patch as
  it is, both places would run at half speed.

### What went wrong

1. **Hang after about two minutes**, twice in two long runs (after about 16,000 and 13,000 turns). Both times the main thread waited
   for the same free lock (0x500311f170). Guess: a lost wake-up in the probe's handling of threads.
2. **Memory grows** by about 145 MB a second while switching: from 5.9 GB to 24 GB in just over two minutes. Paused, it stays flat.
   Cause not found.
3. **Sound.** The game's sound renderer aborts when the place under it changes (`GenerateEffectCommand`). The working runs had
   the renderer turned off after the first turn.
4. **Loading.** A stage change in one place while turns went on crashed once (from main+2807b4c). With turns paused it hung,
   which fits the sound being off: the game waits for it there. So nobody has yet gone through a door while the other played.
5. **Text** in a conversation was garbled in several pictures, and right in others. Guess: the two places share one picture of the letters.

## Player 2 as a full player

Seen in the game's own couch co-op: a leader's pockets or talk do not stop the follower, who walks on. A follower who presses
the buttons for pockets, phone or talk gets nothing. Whoever is leader has all of it, and the game can change the leader
(flow `System_SharePlay_Entry`; player states 7 and 8, read).

So when apart, each player would be the leader of their own place, and pockets, phone, storage and decorating should follow.
Seen for pockets and phone, with the same resident twice; storage and decorating are a guess from that.
**When both are in one place, player 2 is a follower** without pockets or phone, as in the normal game. Settled: the user
accepts this (25 December 2026). Apart, each is the leader of their own place.

## The holes

| Hole | Answer |
|---|---|
| Both go into the same building | Unknown. They must be brought back into one state; joining was not tried |
| One comes out while the other is far away | Unknown, the same joining |
| Both decorate, or one decorates the home the other is in | In two homes: likely possible, not tried. In one home: one at a time, as player 2 is a follower there |
| Both use one storage | Unknown. The save can be shared, but an open storage page may hold its own copy. One at a time is the safe rule |
| Same character for both, or needed in two places | Possible to happen: each state has its own characters. Keeping each in one place needs our own rule; not tried |
| Bells and items in both places at once | Shared pockets of one resident seen. Two residents, and changes to the island, unknown |
| Saving and leaving while apart | Unknown |
| 5:00, holidays, a shop closing | Unknown. Each state has its own clock and events; both must be joined first |
| Clock stands still in menus and decorating | Likely possible per place, as each has its own; not tried. The two clocks must then be kept equal |
| Light, rain, music, sounds | Light seen right in each half. Rain unknown. Sound not possible in the probe; needs part 2 |
| One leaves, or a controller goes off | Unknown, needs joining |
| Flights, visitors, online | Possible: the feature stays off |
| A third and fourth player | Possible in principle: they stay with the main player; not tried |
| Something goes wrong while apart | Copying the save before the first door is possible. That a shared save stays sound is unknown |

## The parts, in order

The first four are the second gate, with nothing for the player to see yet.

1. **Stable turns.** Find the hang and the memory growth; 30 minutes without either. *Risk: medium; the causes are not known.*
2. **Sound of two places.** The sound must run on while the state under it changes. *Risk: high; nothing works yet.*
3. **A door while the other plays.** Loading in one place with turns going on. *Risk: high; crashed when tried.*
4. **One save, two residents, and joining again.** Each place has its own leader; what one changed must be right for the other
   afterwards, in the live objects and not only in the save. *Risk: highest; joining has not been tried, and a mistake damages an island.*
5. **Pictures and speed.** Text, the cost at the Able Sisters, game speed for 60 updates a place. *Risk: medium.*
6. **The rules** of the table above: characters, storage, clock, 5:00, leaving, saving. *Risk: medium, much work.*
7. **Every building**, furnished homes and the finished museum included, then the 30 minutes of the brief. *Risk: medium.*

For information: fewer buildings would not make this much smaller, since parts 1 to 4 are needed for the first one already.

## Not known

- Why it hangs and why memory grows, and so whether it can run for 30 minutes.
- Whether two states can be joined without loss. This decides more than anything else here.
- Whether storage and decorating work while apart.
- Speed on other cards and in furnished homes. The swap uses a Linux call; other systems need another way.
