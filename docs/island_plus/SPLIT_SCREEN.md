# Split screen in one instance (brief O10)

Two residents in the game's own couch co-op (Party Play, "Call Resident" on the NookPhone), each with a view of their own
when they are apart. One picture while they are near each other.

Setting: `video.split_screen = 1` in config.ini (or `NX_SPLIT=1`), off by default. Without it nothing is hooked and the
picture takes the same path as before. Code: `runtime/src/nvn/nvn_split.cpp`, called from the present in `nvn_queue.cpp`
and `nvn_vk.cpp`. It checks that the game is 3.0.3 and stays off otherwise.

## How it works

- **The views take turns.** The game draws one camera a frame. Even frames get the main player's, odd frames the second
  player's; each player sees half of the frames, so 60 a second with the 120 fps game. Each new frame is copied into its half
  of a kept picture, and both halves are shown at every present. A half is the middle of the full picture: as large as
  before, half as wide.
- **Each view follows its player.** In co-op the game's camera looks at the middle of the group, so while there are two views
  both cameras are ours: the game's own distance and tilt, over the player. The speed is in seconds, the same at 30 and 120.
- **What is there.** Terrain, plants, buildings and people are chosen from the camera's own target, so the changed camera
  values stay in the camera for the whole frame, until its next update. Restored too early, the second view had no ground.
- **No pull-back.** The game counts the frames a follower is out of the picture and brings them to the main player at 60. That
  count is kept at 0. (Taking turns already keeps it low, as each player is in the picture every second frame, but not while a
  menu holds one picture.)
- **Split and join.** Two views from `video.split_apart` (95 units, 9 and a half tiles) on, one again under `video.split_join`
  (70).
- **Nothing jumps in between.** Walking apart, the two halves first are the halves of the one picture, both from the game's
  own camera; in half a second each camera goes to its player while the part of its frame that is shown slides from its
  half to the middle, and the line fades in. Together it runs back. The player on the left gets the left half, chosen each
  time they part. When one picture is needed while they are apart, the line slides instead until the main player's view has
  the whole width, so no camera crosses the island; the view stays on the main player until the game's camera, which starts
  between the two, has come to them.
- **One picture for** pockets, phone, conversations, buildings and every other state of the camera but walking and fishing, and
  while a message window is up (over the main player).
- **Buildings.** The game itself takes everybody along when the main player goes in, from any distance, and puts them down
  together at the door.

## Settings and switches

| | |
|---|---|
| `video.split_screen` / `NX_SPLIT=1` | on |
| `video.split_apart`, `video.split_join` | the two distances, in units (a tile is 10) |
| `video.split_smooth` | seconds for the change between one picture and two (0.5); 0 cuts |
| `NX_SPLIT_TEST=x,z` | without a second player: the second view is that far from the main one |
| `NX_SPLIT_TRACE=1` | logs the cameras and the players' positions |
| `NX_SPLIT_PULL=1` | leaves the game's pull-back count alone |

In an input script an item with a 2 in front (`4400:2A`) is the second controller's (`runtime/src/hle_hid.cpp`).

## Measured (RTX 3090, 120 fps game, no window, 8 to 10 seconds each, both players on the island at night in winter)

| | frames a second (lowest to highest of 60) | replay | game's main thread |
|---|---|---|---|
| on, near: one picture | 120.0 (120 to 120) | 3.83 ms | 3.74 ms |
| on, 300 units apart | 120.0 (120 to 120) | 3.77 ms | 4.25 ms |
| on, 850 apart | 120.0 (119 to 121) | 3.34 ms | 4.12 ms |
| on, far apart, both running | 120.0 (116 to 121) | 3.47 ms | 4.15 ms |
| off, near | 120.0 (120 to 120) | 4.07 ms | 3.91 ms |
| off, main player at the far place | 120.0 (120 to 120) | 2.90 ms | 3.58 ms |
| off, running | 120.0 (120 to 120) | 3.41 ms | 3.83 ms |

Milliseconds are processor time for each frame, of 8.3. So each player gets 60 pictures a second. Two views cost about half a
millisecond on the main thread, and two worker threads go from about 1 ms to 2 or 3. The highest possible rate was not found:
the display's tick holds the game at 120. Built-in Radeon: 34 to 44 frames a second in the 120 fps game, 30 in the 30 fps one.

## The clock, the map and the phone sign

They look and sit as in one picture, over both halves, and come and go as the game has it: when the main player stands still.
What the second player does makes no difference.

- The game draws its UI over the finished scene, after the tonemap. `split_before_ui` runs in between: it lays the newest scene of
  both views under the corners where the signs go (`kBands`), so the game itself draws and fades them over both, in every frame.
- Outside those corners the UI belongs to a view (the marker over the main player, a name over a head) and is shown with it.
- The scene is linear RGB10A2 and the window's picture encoded RGBA8, so there is a kept picture of each. While a view slides, what was
  under its corners is taken from the first and encoded.
- Something tied to a place in the world that comes under a corner can flicker there, as each view has it elsewhere. Not seen yet.

## Not done, or not known

- Temporal antialiasing, upscaling and frame generation are not switched off by the setting. They use the frame before, which is
  the other player's: leave them off. Not tried together.
- Only two views: a third or fourth player has none.
- A tree in front of a player hides them more easily, as a view is only half as wide.
- Not tried: a real window and two real controllers, fishing, visitors' and online sessions, day, rain, and 30 minutes of play.
- Whether taking turns changes what the game does near its camera (which animals appear, sounds) was not looked into.
