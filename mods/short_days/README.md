# Short Days

A day in 20 minutes and a year of 20 days, so that you see every season in an evening or two. It changes nothing else: play the
normal game with it, or [Island Plus](../island_plus/README.md), which is made for it.

> **Back up your save first.** The island lives through many days, and the dates in your save go with them.

## Installing

1. Put the folder `mods/short_days` in your game folder.
2. Turn it on in the launcher's **Mods** window, or in `config.ini`:

   ```ini
   game.mods = short_days
   ```

   With Island Plus: `game.mods = island_plus, short_days`.
3. In the game, press **F1** and open the **Mods** page to change its settings.

It starts once your island's first day is over; turn it on then, as a new island's first day was not tried with it. It needs this version of the port, whose clock a mod can steer.

## What it does

| Feature | What it does | Where to find it | Limits |
| --- | --- | --- | --- |
| A short day | A day lasts 20 minutes, 14 of them daytime. The island's time is the mod's: it is kept with the save, stands still while the game is closed, in menus, conversations and while decorating, and shops never close (with Island Plus, Nook's Cranny does once Timmy and Tommy have a home). | Nowhere; it just works. | The first day is in your own time. In an online session the day runs at its normal speed. |
| Calendar | A year of 20 days, five in each season: at 5 AM the island goes to the next one. The four holidays stay, other events do not take place, birthdays do, and each night counts as one. | Nowhere; it just works. | Needs days of 20 minutes. At the end of the year the island goes back to 2027. |

## Settings

| Setting | What it does | Default |
| --- | --- | --- |
| A day in 20 minutes | 14 of them daytime. Off: the clock you chose in Game. | On |
| Time waits for you | It stands still in menus, conversations and while decorating. | On |
| Shops never close | Nook's Cranny and the Able Sisters. With Island Plus, Nook's Cranny closes at night while Timmy and Tommy have a home. | On |
| A year of 20 days | Five days in each season, and at 5 AM the island goes to the next one. Needs days of 20 minutes. | On |
| Birthdays on played days | A villager's birthday is on the nearest played day; yours is played as it is. | On |
| Quiet mornings | The morning announcement says nothing, except on the four holidays. | On |

## Good to know

- Crops, flowers and letters go by days: what takes three days takes an hour.
- The date of one island is kept in `user/mod_data/short_days.json`. Before you start another island or switch to one, close the
  game and move that file away; put it back when you return to the first.
- Turned off, the island is on your computer's date again, which can be before the island's last day.
- A year of 20 days needs days of 20 minutes: with a longer day, a day of the year lasts longer.
- The game's own clock stops at 2099; after that the island's year goes back to 2027.
