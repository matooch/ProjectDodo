# One inside, one outside: result of the study (O11)

**Go, after the third gate (25 December 2026).** Storage and decorating while apart work, and nothing was lost by it.
It is still a probe, not a feature. **Our own split and join** (step 1 of what is left) **works in the probe too**: no phone, no loading picture,
nobody is moved, and player 1 stands still for about 0.2 s (up to 0.85 s on a busy PC). See its section below.

| Third gate | Result |
|---|---|
| 1. Storage and decorating while apart | **Go.** All counts right after joining, saving and a restart |
| 2. Both changing the island | **Go, with a rule:** join at the door. Two players taking one item in the same frame doubled it |
| 3. Saving and a new day while apart | **Go.** Every save was whole; the day's work ran only once each time, in two tries |
| 4. Joining from inside a building | **Works** through the phone. Our own way since then: seen outside and at a door |
| 5. Furnished homes, finished museum | **Go** at 30 fps. Hardly measured at 120, and no home packed with furniture |
| 6. The 30 minutes, two residents | **Go.** No hang, no fault; 114 turns a second on average instead of 120 |
| 7. Letters, name tags | **Found and answered** in the probe |

The second gate (stable turns, joining, doors, sound) is further down. Nobody has listened to the sound yet.

**Decided by the user (25 December 2026):**
- One running program that holds **two whole states of the game** and swaps them each frame is accepted. It is not two linked
  copies talking to each other, yet it is not one island with a room open in it either.
- About half a second of standing still for the other player at each door is accepted. Shorter is welcome, not required.
- The work stays on its own branch, `ip/two-places`. It is not merged into `island-plus` or `main` unless the user says so.
  `island-plus` may be merged into it.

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

## What was run and seen in the first study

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

Not run then: anything bought, stored or decorated while apart; the finished museum and its wings; upper floors and cellars; saving
while apart. In these runs both places had the **same resident** as main player.

### Time (RTX 3090, 120 fps game, island and Nook's Cranny)

- 120.0 turns a second, so 60 pictures a second for each player, for about two minutes, until a hang that is now solved.
- A turn cost about 0.95 ms (memory 0.8, graphics objects 0.14), the worst 5.2 ms. The game itself took 4.0 ms at first, 5.5 later.
- The Able Sisters were slower: 73 turns a second, with 6.8 ms for graphics objects. One reading, just after the start;
  whether it settles is not known.
- On the built-in Radeon it held the 30 of the 30 fps game.
- Read, not tried: each place gets 60 of the 120 updates, so each needs the game speed made for 60. With the 120 patch as
  it is, both places would run at half speed.

## The second gate

### 1. Stable turns

Seen: 30 minutes at the 120 fps game with both players walking, about 180,000 turns. No hang, no crash; I ended it myself.
Memory was at 6.09 GB after five minutes and at 6.16 after thirty: about 3 MB a minute, not explained, against 145 MB a second before.
Both places had the same resident. A second test game ran for much of the time.

- 120 turns a second while one was in the shop. Later both were on the island and it was 104 on average.
  That is not a slow leak: the graphics objects to swap went from 4,000 to 10,900 in one step and stayed there.
- 132 turns were put off because a thread was not ready. Three times both players stood still for up to 3 seconds.
  That was a wait in the probe, removed afterwards (part 3). The 30 minutes were run again on the newer build: third gate, part 6.

The causes, all in the probe and not in the game:

| Fault | Cause | Answer |
|---|---|---|
| Hang on 0x500311f170 | A turn was made while a shared thread held a lock the other place waited for | A turn only when every shared thread rests at the same point in both places |
| Hang in a shared worker | Its stack and registers belonged to one place only | Both are kept per place |
| Crash after a while | Thread objects of the sleeping place were freed | They are kept alive |
| 145 MB a second | Old command lists were never thrown away | Kept per place, and thrown away again |

### 2. Joining again

How it was done, only with what the game has: split while both stand still in a party. In one place the lead goes to player 2, who
ends the session; in the other, player 1 ends it. Each is then alone in their own place, with phone and pockets.
To join, player 2's state is dropped and player 1 calls player 2 with the phone.

Seen, two residents, on a copy of a two-player save:

| Apart | After joining, saving and restarting the ordinary build |
|---|---|
| Player 2 walked into the Resident Services tent, sold 12 apples for 6,000 Bells, bought a bucket for 1,000 | 5,000 Bells, the bucket, no apples |
| Player 1 dropped 9 branches on the island during that talk | Not in the pockets; 9 on the ground, and could be picked up |

The apples and branches were given by a script; the trades and the drop were the game's own. An earlier run, with a dropped hat
and an item given to player 2 but no trade, also lost nothing.

- **What survives:** the state on the island. The save is one for both, so pockets and Bells need no carrying over.
- **The rule:** one split was made by accident during a villager's talk. The talk then went on in both places, and one
  gift was given twice (two hats in the pockets). So: no split and no join while a talk, menu or animation is running.
- **Not nice yet:** calling goes through the phone and a loading picture, and puts both on the plaza. A feature needs its own
  way, which is not written. Ending the session also put player 1 in front of their tent.

### 3. A door while the other plays

Seen: out to the island where the other player was, and in again, three times each in one run; also from the shop to the museum
tent, and player 2 leaving the tent through its real door. No crash, no hang; both went on playing.

- The other player stands still for about 0.5 seconds going in and 0.6 to 0.8 going out. It was 6.4 seconds at first, because the
  probe waited for a thread that waited for the game. Without a second place the same door has no such pause.
- Guess: loading in smaller pieces between turns would shorten it further. Not tried.
- After leaving, there are **two live copies of the island** until the players are joined. See the third gate;
  the rule is to join at the door.

### 4. Sound

Seen in the log: at 120 turns a second both places made all their sound on time, 2,000 of 2,000 pieces in ten seconds, and it was mixed
without gaps. In the 30 minutes it ran dry in 10 of 196 ten-second windows, once or twice each. The abort came from a work buffer that was not swapped.
Doors work with sound on. **Not listened to**, and which place should be louder is not decided.

## The third gate

"Counted" means pockets, storage, room and ground of both residents, before the join and again after joining, saving and
restarting the **ordinary** build. The items to start with were given by a script; all that follows was done with the buttons.

### 1. Storage and decorating while apart

Seen: player 2 went into their home by the real door while player 1 walked, opened pockets, placed one thing and dropped another.
Player 2 took out of storage and put in, used decorating mode, changed wallpaper and floor (the old ones went to storage),
turned, moved, placed and picked up furniture.

- Counted: all equal. One item more was a villager's present, given once.
- In the other player's home, player 2 can walk about, but storage and decorating do nothing, as in the normal game.
- Each resident has a storage of their own. Player 1 at a storage shed and player 2 at the storage page at home, both open, putting in and
  taking out at the same moment: counted right. So "both use one storage" does not come up between two residents.

### 2. Both changing the island

After player 2 comes out there are two live islands until the join.

- The ground is one for both, as it is in the save. What one drops the other's game knows at once, but **does not draw**, and a taken item
  stays as a ghost, until that island is loaded again. Coming out of a door loads it.
- Both picking up the same branch **in the same frame: two branches**. A few seconds apart, in either order: the second gets
  nothing. Times in between were not tried.
- What both did on the two islands (shed, furniture, branches) was right after the join and a restart.
- Both shaking the same peach tree, a few seconds apart: three peaches, not six. The second player still sees the fruit on the tree.
- Not tried: digging, terrain, trees and flowers changed by both.

So the rule stays: join at the door. Until then the wrong picture and the same-frame case are real.

### 3. Saving and a new day while apart

| Case | Seen |
|---|---|
| Autosave with player 2 inside, two of them, each copied when written and started on the ordinary build | Both held what each player had at that moment |
| Player 1 presses Minus, "Save and end", with player 2 inside | "Save complete"; all counts right after a restart |
| 5:00 with player 1 outside and player 2 inside | Player 1 got the morning announcement, player 2 played on. The day's work ran once |
| Player 2 comes out after it | Their own announcement; the work was called with "0 days", so nothing a second time |
| 5:00 with both on the island | The first did the day's work, the second got "0 days" |
| Save after the first new day, not joined; and joined after the second | Counted: all equal |

- There is one save for both, and it is written by whichever place saves. "Save and end" ends only the place that asked; a feature must end both.
- Not tried: 5:00 in the middle of a talk or while decorating, the 20-minute day as a speed (the clock was set to 4:58:30
  instead), a holiday, a shop closing with someone in it.

### 4. Joining from inside a building

- Seen: joined while player 2 was still in their home, right after decorating. Counted: all equal.
- Seen: player 1 can make the call from inside their own home. The loading picture still comes, and both then stand on the plaza.
- So a party in the room where they are is nothing the call can give.
- Read, in the flow `System_SharePlay_Entry`: the call is "prepare the entry", choose a resident, then a change of stage to
  `cGrowUpPlayerSwitch`, where the controllers are asked for. Leaving is "quit", then the same change of stage.
  It is refused in dreams, online, on other islands, in a birthday room and while a villager's home is being decorated.
- Read: a follower has states for starting outdoors and starting indoors, so the game can begin a party in a room.
- Guess: a join of our own is "prepare the entry" with the resident chosen by us, then the ordinary change of stage of a door in place
  of `cGrowUpPlayerSwitch`. What must be found: where the list of players is kept, how the second controller gets
  its resident, and whether any change of stage brings in the second player. If so, player 1's place loads once more at each join,
  which is a fade and not only half a second.

### 5. Large buildings

30 fps game, RTX 3090, the island in the other place. All held 30 turns a second, except in the seconds of loading (22 to 25):

| Place | Graphics objects | Time for them | Memory of the program |
|---|---|---|---|
| Finished museum, entrance | 14,452 | 2.8 ms | 5.96 GB |
| Fish, full collection | 14,371 | 3.3 ms | 6.16 GB |
| Insects, full collection | 14,832 | 3.4 ms | 6.31 GB |
| Fossils, full collection | 15,622 | 4.3 ms | 5.95 GB |
| Nook's Cranny, large | 15,458 | 3.1 ms | 5.98 GB |
| Able Sisters | 13,819 | 4.2 ms | 6.03 GB |
| Resident Services, building | 15,462 | 4.5 ms | 5.94 GB |
| A villager's furnished home | 499 | 0.3 ms | 5.94 GB |
| Isabelle's home, one piece in it | 247 | 0.2 ms | 5.92 GB |

- "Full collection" is 316 pieces written into a copy of the save.
- The museum showed a new hang: a worker thread that ended in one place could not be ended in the other. Answered in the probe, by keeping
  what each thread number means per place; the walk through the halls then ran without one.
- Two buildings at once (fossils and a home) also ran and drew right; it came about by mistake and was not tested further.
- Not seen: the art hall, the cafe, a home packed with furniture, upper floors.
- Read from the numbers: at 120 fps a turn has 8.3 ms. The game's 4 and these 4 to 5.5 do not fit well, so large buildings would run
  somewhat under 120. This was measured only for two islands (part 6).

### 6. The 30 minutes, two residents

Seen: 28 minutes from 19:20 to 19:48, two residents on the island at the 120 fps game, walking and opening pockets and phone. No hang, no crash,
no fault of the card. Another test game ran for most of the time.

- 114.5 turns a second on average; 589 of 805 readings were under 119. So 57 pictures a second for each player, not a full 60.
- Memory 6.10 GB after half a minute, 6.15 after 18 minutes, and the same at the end.
- The worst turn took 12 ms. 376 turns were put off. Sound ran dry in 20 of 198 ten-second windows.
- Both stayed on the island. Going through doors was not part of it.
- Joined afterwards, saved and restarted on the ordinary build: both residents had exactly what they started with.

### 7. The faults of the second gate

- **"KIND violation" was a mistake of the test.** A script had been stopped before the split, and turns were made without one. Doing that again brings
  the fault, two of two. Turns right after a real split, both on the island: 0 faults in 20 fresh starts. The probe now refuses such a turn.
- **Letters.** The game draws letters with the processor into large shared pictures. Memory was kept per place, but the picture on the
  graphics card was one, so one place's letters landed in the other's. With a picture for each place, menus, talks and
  name tags were right in all pictures looked at, with both places drawing text.

### What of the probe can stay

| Can be kept (to be cleaned up) | Must be written again |
|---|---|
| Swapping memory by address; a turn only when all shared threads rest at the same point | Starting and steering by command files and lists in the environment |
| Stack, registers and thread number per place | Fixed addresses and thread numbers of this one version |
| Command lists, put-away graphics objects and letter pictures per place | Splitting and joining through the phone's menus |
| Sound made per place and mixed; a turn put off instead of waited for | Which controller belongs to whom |

With the split screen as it is in `island-plus` now, three things have to fit together: a half is a place and not a camera, the clock, map and phone
sign over both halves must be drawn once from one of the places, and the 95 and 70 units of splitting must not act while apart.
This branch has that split screen merged in, but the probe was not built on it.

### What is still wrong

1. **The split and join** were the game's phone menus, with a loading picture and both moved to the plaza. Solved since, see the next section.
2. **One item taken by both in the same frame** is doubled, and changes of the other are not drawn, while both are on the island unjoined.
3. **Speed** at 120 fps with two islands or a large building, and on other cards.

## Our own split and join (step 1)

### What was read

- **Who plays** is a table of 8 places at `*(0x53ee400)`, 0x13f0 bytes each: in use +0x13d4, which resident +0x13d5, somebody online +0x13d0.
- **The co-op manager** is `*(0x4bd19d8)`: leader's place +0x158, co-op on +0x15c, how many follow +0x160, a list of who shall play
  +0xf8 (count), +0x100, +0x108 (free entries), an own state +0x10 and the number of controllers it waits for +0x50.
- **"Prepare the entry"** (0x7261d0) only empties that list and puts the leader in. The cards then add who was chosen. Nothing else is prepared.
- **"Setup"** (0x724be0) does the work: it compares the list with the table, lets go of who is no longer in it, puts in who is new and loads
  their model, sets the leader, turns co-op on for two or more and off for one, and tells the controllers how many there are.
- **"Quit"** (0x726d24) makes a list with only the leader. "Setup" then ends the co-op.
- **When:** the call goes to the stage `cGrowUpPlayerSwitch`, where nobody stands. The flow `System_GrowUp` calls "Setup" there and then asks for
  an ordinary change of stage to the plaza. The controllers are asked for only after that, on the plaza (`System_SharePlay_Controller`).
- **The second controller** is tied to its player only by order: first place, first controller. Pressing L and R does no more than swap the
  controllers into that order (0x8b5ec0) and mark them as seen.

### The way that works: only the other figure goes and comes

Player 1's place is never loaded again, and nobody is moved. All of it is done with functions of the game's own:

- **Making a figure:** 0x22564c0 (resident, where and how, way, online), which the game calls for each resident when a place starts.
  It also works in the middle of a place, on a copy of the values it was last given.
- **Taking a figure away:** 0x5fb3d0 (figure), the game's request to end any of its objects.
- **A join:** list of two, "Setup", one frame later the figure of player 2 at the door, then 0x726c58, the end of the game's own join.
  That last one starts the watch over the controllers and the leader's mark. Without it the camera stayed where it was after the next door they
  took together.
- **A split:** the state is copied. In place 0 player 2's figure is taken away, then list of one and "Setup". In place 1 player 2 makes an ordinary
  change of stage through the door; while nobody stands there: list of one (player 2) and "Setup". The watch over the controllers is ended in both.
- **Only when free:** both must stand, walk or run. With the pockets open the request waited until they were closed. A join also waits
  until a second controller is connected: with too few the game itself ends the party and goes back to the last auto-save.

### Ten splits and joins in one run

Seen on 25 December 2026, once before and once after the last correction (0x726c58), each time in one running game:

- Ten rounds, each: together outside; split; player 2 in their home, player 1 outside; both walk with their own controller; join.
  Odd rounds joined beside player 1, even rounds at player 2's door with player 1 a few steps away. No hang and no failed round.
- While apart player 1 laid 4 items on the island and player 2 laid 3 in their home (tries at taken spots were refused by the game).
- Then saved from the phone and started again on the ordinary build, as each resident: pockets, storage and the room equal for both.
  Outside 3 of the 4 items were there. The same four laid in an ordinary game without any split leave the same 3 after a restart, so it is
  the spot and not the split.
- Ordinary doors after a join of our own, both together: in, out, and walking on, with the camera and the leader's mark as after the phone's join.

### How long somebody stands still

| | Player 1 (stays) | Player 2 (goes through the door) |
|---|---|---|
| Split | about 0.2 s (190 to 245 ms). With the graphics card and the PC busy with another program: 0.35 to 0.85 s | the same, then an ordinary door: 2.8 s until they stand in the room, since each place gets half the turns at 60 a second |
| Join | about 0.02 s (busy PC: up to 0.11 s), no frame longer than 0.034 s after it | figure there after 2 frames (0.07 s) |

The copy is still a plain one of the whole state.

### Faults found and removed on the way

- **Turns stood still for up to 45 seconds** after some splits: the game's sound thread was copied while it waited inside the runtime, a point it seldom
  comes back to. No split or turn is made there now; the runtime leaves out one signal so that the thread rests at its usual place.
- **Threads of ended places were counted again at every split** (8, 16, ... 1084 after ten) and slowed it down. Now 8 each time.
- **Player 1 once came along into the house:** the short moment with nobody in the place was missed. The list is now also set in the function that
  makes the figures. It came up once in 13 splits; not again in the 20 since.

### Not tried

- A join inside a building where player 1 already is, or in a shop or the museum, by this way.
- A split or join while a villager talks to somebody or a visitor is there; only pockets and the follower's catching up were seen to make it wait.
- A real door: the test asks for it by command, next to the door. There is no fade yet, so player 2's figure vanishes and appears at once.
- Whether something else than the camera and the controllers keeps note of who is there (none seen). Memory grows by about 9 MB a round.

## Player 2 as a full player

Seen in the game's own couch co-op: a leader's pockets or talk do not stop the follower, who walks on. A follower who presses
the buttons for pockets, phone or talk gets nothing. Whoever is leader has all of it, and the game can change the leader
(flow `System_SharePlay_Entry`; player states 7 and 8, read).

So when apart, each player is the leader of their own place. Seen with two residents for pockets, phone and trading;
storage and decorating too (third gate).
**When both are in one place, player 2 is a follower** without pockets or phone, as in the normal game. The user accepted this
at first (25 December 2026), then asked for more: player 2 should play their own game, with their own pockets and
conversations, and that as a part of this branch (26 December 2026).

**Both in a menu or talk at the same moment, also side by side,** is wanted (26 December 2026). One place cannot do it: the game has
one leader, one set of pockets on the screen and one conversation at a time. Two places can, so they are to part **where they stand**:

1. Both walk about in one place, as now. Player 2 presses the button for pockets or phone, or talks to somebody.
2. The place is copied on the spot, and the screen shows two halves. In the copy player 2 is the leader, at the same spot, and what they pressed
   opens there. Player 1 goes on in the other half and can open what they like. A few steps apart or an island apart makes no difference.
3. When player 2 is done and both are free, they are joined where they stand. If they are far apart by then, the halves simply stay.

| What it needs | State |
|---|---|
| A copy in about 0.2 s, a join in about 0.02 s | Seen, with player 2 going through a door |
| Player 2 leads the copy **without a change of place** | Not tried, and the main risk: until now their place was loaded anew. The game does change leaders by itself |
| The press is passed on, so that it need not be pressed twice | Not tried |
| Menus and talks inside a half | They are up to about 80% of the picture's width and a half has 50%, so they are drawn smaller in the half, by about a third. Not tried |
| Both talk to the same villager | A rule: whoever comes second waits, as the villager is in both places |
| Both take one item, or see what the other just put down | As in the third gate; short menus and a join after each keep it small |
| The other player in one's half while apart side by side | Not there, for as long as the menu is open |

Where it does not work the ground is the same as before: player 2 follows.

**Finds of their own** comes besides: what player 2 picks up, catches, digs up or shakes down while together goes to their own pockets, and
to the box in Resident Services only when those are full.

What stays with player 1 throughout: visitors, going to other islands, saving and ending.

## The holes

| Hole | Answer |
|---|---|
| Both go into the same building | They must be joined first. Joined outside, both go in by the ordinary door as in the normal game (seen) |
| One comes out while the other is far away | Joining puts player 2 at their door and the game then brings them to player 1, as it does when a follower is too far away |
| Both decorate, or one decorates the home the other is in | Only the owner can decorate a home, so in one home it does not come up. Both decorating their own at once: likely, not tried |
| Both use one storage | Does not come up: each resident has their own. Both open at once was counted right |
| Same character for both, or needed in two places | Possible to happen: each state has its own characters. Keeping each in one place needs our own rule; not tried |
| Bells and items in both places at once | Right after a restart, also with both changing the island. Exception: one item taken by both in the same frame |
| Saving and leaving while apart | Saves are whole. "Save and end" ends one place only; it must end both |
| 5:00, holidays, a shop closing | A new day works apart and is done once. Holidays and closing shops: not tried |
| Clock stands still in menus and decorating | Likely possible per place, as each has its own; not tried. The two clocks must then be kept equal |
| Light, rain, music, sounds | Light seen right in each half. Rain unknown. Sound runs in both, not listened to |
| One leaves, or a controller goes off | Seen: when a controller is missing the game ends the party and goes back to the last auto-save. This must be caught while apart |
| Flights, visitors, online | Possible: the feature stays off |
| A third and fourth player | Possible in principle: they stay with the main player; not tried |
| Something goes wrong while apart | Copying the save before the first door is possible. The shared save was sound after two joins |

## The parts, in order

The third gate is passed, and step 1 is shown in the probe. Steps 2 to 8 are not begun. The order is now 7, 2, 8, then 3 to 6:

1. **Our own split and join**, without phone, loading picture or moving anybody, and only when nothing is in progress. **Shown in the probe**
   (see above); to be written properly together with step 2.
2. **Turns made properly** in the runtime instead of the probe, on the split screen of `island-plus`. *Risk: medium.*
3. **Doors**: split and join at a real door, a shorter pause. *Risk: medium.*
4. **The rules** of the table above: characters, leaving, controllers, the same item at once, clock. *Risk: medium, much work.*
5. **Speed** at 120 fps with large buildings, game speed for 60 updates a place. *Risk: medium.*
6. **Every building**, with the staff, then the 30 minutes of the brief. *Risk: medium.*
7. **Finds of player 2's own** while together. It does not need the steps before. Check: full pockets, a restart, the counts of both.
   *Risk: low to medium.*
8. **Parting where they stand**, as above. It needs step 2. First a test in the probe whether player 2 can lead the copy on the spot: that decides
   whether the rest is built. Then menus in a half. *Risk: high until that test.*

For information: fewer buildings would not make this much smaller, since most of this is needed for the first one already.

## Not known

- One character needed in both places; holidays; a shop closing; 5:00 in a talk.
- How it sounds.
- Speed at 120 fps in large buildings and packed homes, and on other cards. The swap uses a Linux call; other systems need another way.
