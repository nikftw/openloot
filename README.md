# OpenLoot

Raid loot council addon for WoW Forever. Minimal memory and event footprint, the raid leader and anyone in the raid who can see officer chat handle council/awards.

Copy the `openloot` folder into `Interface/AddOns`. The folder name stays `openloot`. `/ol` is `/openloot`.

- `/ol run` start a loot session, raid leader only. Asks every raider for the rare-or-better gear, tokens and recipes they looted in this raid that can still change hands. Never ammo, consumables, bags, reagents, trade goods or gems. Items bought, crafted or carried in from elsewhere are never listed, nor items already awarded and waiting to be traded. Raiders on an older version are named and left out.
- `/ol mule {name}` that character takes the loot. `/ol mule` clears it and the leader takes it again.
- `/ol trade` items still in your bags that were awarded to someone else.
- `/ol demo` (development copies only) a simulated 30-item loot session on your client only: sample raiders answer, sample officers vote, and you can respond, award, reassign, skip and reopen. Nothing is sent or kept. `/ol demo off`, or closing the council window, ends it. Not while OpenLoot runs for a raid.
- `/ol v` who is current, outdated, or missing the addon.
- `/ol h` award history, latest session first, export if needed.
- `/ol show` show or hide the loot windows of the running session.
- `/ol minimap` show or hide the minimap button.
- `/ol config` settings: window size, text size, lock windows, sound and taskbar flash when a session starts, and the minimap button. Window positions are kept per window. Windows size themselves to fit and can't be resized by dragging; the window size setting scales them all.

The minimap button: click shows or hides the loot windows, shift-click opens the history, right-click the settings, drag moves it around the minimap.

In the loot window, hovering an item compares it with what you wear.

In the council window, a name shows in brackets how many items that player got this session; hovering it lists them, with the last four weeks and all-time counts by response. Click a column title to sort by it, again to reverse, a third time for the default order. The history has an All sessions entry, a search by player or item, and a By player view with each player's totals.

Every login, reload and zone-in to a raid asks the raid leader whether to run OpenLoot. `/ol run` asks too if it is not on yet, and starts the session on Yes. Yes makes you the runner (or keeps it on, mule and all). No turns it off for the whole raid. Closing the prompt changes nothing. The collector is the pack mule, or the raid leader when no mule is set.

| Loot method | No mule | Mule set |
| --- | --- | --- |
| Group loot | Leader has Pass on Loot off and needs every roll. Everyone else passes. | Mule has Pass on Loot off and needs every roll. Everyone else passes, the leader too. |
| Master loot | The leader loots a boss and every item goes straight into the leader's bags. | The leader loots a boss and every item goes straight to the mule. |

Master loot hands items out with no prompt and no chat line. Only the raid leader can be master looter. The mule leaving the group puts the loot back on the leader. Leaving the group turns OpenLoot off and restores Pass on Loot. Pass on Loot is only forced for the raid whose leader turned OpenLoot on: it is also put back after logging in outside a raid group, when the raid has a different leader, when the leader does not confirm within 30 seconds of being asked, and for the leader on handing over the lead. Zoning in and out, or dying and running back, changes nothing.

During the raid the addon sends nothing. The leader tells the raid once when OpenLoot is turned on or the mule changes. Anyone else with the addon asks the leader once, by whisper, after logging in, reloading, or joining a raid group, and the answer sets their Pass on Loot. A party never asks; a party converted to a raid asks then. A session starts with `/ol run`, which is the only time raiders are asked for their bags.

Responses are BIS, Upgrade, Offspec, or Pass, plus an optional note. The raid leader and officer chat get the council window. Other raiders' responses and the council's votes are kept only by officers. Award, Skip, and Disenchant apply immediately. A settled item can be reassigned: hover another raider and click Reassign, or click Reopen to put it back up. The raid is told, history keeps only the latest award, and the holder trades the new winner. The raid leader closing the council window ends the session. Other close buttons only hide that window.

The person who has an awarded item is the one who trades it. A reload or zone change keeps the session. Leaving the group clears it. Replacing a session asks first. Window positions, sizes, and opacity are remembered.

## Release build

`./build.sh` (Git Bash) writes `dist/openloot-<version>.zip` with one `openloot` folder for `Interface/AddOns`. The demo is a development tool: the repo's `.toc` has `## X-Demo: 1` and lists `Demo.lua`, and the release build leaves both out, so a release has no `/ol demo`.

## Events

The collector is the pack mule, or the raid leader when no mule is set. Solo, OpenLoot listens to two events. Nothing runs every frame: window dragging and resizing are watched only while the mouse button is held.

| Event | Listening | Does |
| --- | --- | --- |
| `ADDON_LOADED` | Load, then off | Starts the addon |
| `PLAYER_ENTERING_WORLD` | Always (loading screens only) | Wakes inside a raid and asks the leader, idle everywhere else. Entering or leaving a raid always has a loading screen, so no zone events are needed |
| `GROUP_JOINED` | Always (fires once per join) | Turns on the group events below |
| `GROUP_ROSTER_UPDATE` | In a group | Re-read once, 0.3s after a burst. Checks the leader and the pack mule, asks a new leader about OpenLoot |
| `GROUP_LEFT` | In a group | Clears the session and restores Pass on Loot |
| `CHAT_MSG_ADDON` | In a raid | OpenLoot messages only. Not in parties or dungeons |
| `CHAT_MSG_LOOT` | In a raid instance | Notes what you loot, so `/ol run` lists unbound raid drops but not BoEs brought in. Bound drops still in their trade window are listed whether noted or not |
| `START_LOOT_ROLL` | Collector, in the raid | Auto-need |
| `CONFIRM_LOOT_ROLL` | Collector, in the raid | Hides the need confirm |
| `LOOT_READY` | Raid leader, in the raid | On master loot, gives each item to the mule, or the leader |
| `CONFIRM_LOOT_DISTRIBUTION` | Raid leader, in the raid | Hides the master loot confirm |
| `TRADE_SHOW` | You still owe a trade | Puts those items in the window |
| `TRADE_ACCEPT_UPDATE` | You still owe a trade | Notes what you put in |
| `TRADE_CLOSED` | You still owe a trade | Stops watching that trade |
| `PLAYER_LOGOUT` | While `/ol demo` runs | Puts your real data back before it is saved |
| `UI_INFO_MESSAGE` | Trade window is open | Drops the row when the trade completes |
