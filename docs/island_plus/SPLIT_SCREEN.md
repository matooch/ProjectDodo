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
- **One picture for** pockets, phone, conversations, buildings and every other state of the camera but walking and fishing, and
  while a message window is up (over the main player).
- **Buildings.** The game itself takes everybody along when the main player goes in, from any distance, and puts them down
  together at the door.

## Settings and switches

| | |
|---|---|
| `video.split_screen` / `NX_SPLIT=1` | on |
| `video.split_apart`, `video.split_join` | the two distances, in units (a tile is 10) |
| `NX_SPLIT_TEST=x,z` | without a second player: the second view is that far from the main one |
| `NX_SPLIT_TRACE=1` | logs the cameras and the players' positions |
| `NX_SPLIT_PULL=1` | leaves the game's pull-back count alone |

In an input script an item with a 2 in front (`4400:2A`) is the second controller's (`runtime/src/hle_hid.cpp`).
