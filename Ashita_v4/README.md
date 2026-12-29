# hxiclam
This is an Ashita v4 addon that acts as a tracker for clamming in FFXI; specifically developed for HorizonXI server. This addon is modeled after [HGather](https://github.com/SlowedHaste/HGather) by SlowedHaste.

## Screenshots

These show sample data. The font in game may look a little different.

**Clamming window**

![Clamming window with a bucket in progress](../Media/hxiclam_1.png?raw=true)

**Turn in warning and a highlighted valuable item**

![Clamming window at 95/100 with the turn in warning](../Media/hxiclam_2.png?raw=true)

**Settings (/hxiclam), General tab**

![General settings tab](../Media/hxiclam_3.png?raw=true)

**Share tab**

![Share tab with a message preview](../Media/hxiclam_4.png?raw=true)

**Characters tab**

![Characters tab](../Media/hxiclam_5.png?raw=true)

**Item Price tab**

![Item Price tab](../Media/hxiclam_6.png?raw=true)

## Commands
/hxiclam - Opens or closes the configuration menu

/hxiclam help - Lists the commands in chat

/hxiclam show - Shows the hxiclam window

/hxiclam hide - Hides the hxiclam window

By default the window always shows in Bibiki Bay and is hidden in every other zone. Hiding it there lasts until you next enter the zone. To force it visible in another zone, use /hxiclam show or tick "Force Show In Every Zone" on the General tab; it stays until you use /hxiclam hide, log out or reload. Untick "Only Show In Bibiki Bay" on the General tab of /hxiclam to show it everywhere.

/hxiclam share - Shares your stats to the channels ticked in the Share tab

/hxiclam share <s|p|l|l2|sh|yell> - Shares your stats to that channel

/hxiclam share t <name> - Shares your stats in a tell

/hxiclam update - Updates the pricing and weight for items based on the item pricing and item weights in the editor

/hxiclam update pricing - Updates the pricing for items based on the item pricing in the editor

/hxiclam update weights - Updates the weight for items based on the item weights in the editor

/hxiclam clear - Clears the clamming bucket and session data

/hxiclam clear bucket - Clears the clamming bucket data

/hxiclam clear session - Clears the clamming session data

/hxiclam reset - Resets the session profit (lifetime profit is kept)

/hxiclam reset lifetime - Resets the lifetime profit

/hxiclam bucket on | off - Marks the bucket as in use or not, if the status is wrong

/hxiclam bucket rebuild - Rebuilds the bucket contents from the activity log

/hxiclam skill <value> - Sets the tracked clamming skill

/hxiclam theme [name] - Applies a theme preset (no name lists them)

/hxiclam items [on|off] - Shows or hides the per item report

/hxiclam save - Saves the settings

/hxiclam reload - Reloads the settings from disk

/hxiclam debug - Logs the next 25 chat messages and their chat modes to debug_modes.log, for troubleshooting

## Session and gil/hour
The session profit, gil/hour and skill gained start over with **/hxiclam reset**, the Reset Session button, or when the addon loads (untick "Reset Session On Load" on the General tab to keep them). Finished sessions are listed under Previous Sessions. The gil/hour clock pauses once you have been idle for 10 minutes, and that idle time stays out of the rate when you start clamming again. You can change the minutes or turn this off on the General tab.

Profit and skill are saved whenever you get, turn in or lose a bucket and on every skill-up. The bucket is saved on every dig.

## Share
The Share button in the window opens a menu to send your stats to Say, Party, Linkshell, Linkshell2, Shout, Yell or a Tell. The Share tab in the configuration window picks the channels used by **/hxiclam share**, which stats are included (bucket weight, bucket profit, bucket items, session profit, gil/hour, last session, clamming skill, skill-ups/hour, lifetime profit, last found items), the message prefix, and shows a preview. Long shares are split into several messages sent 2 seconds apart.

## Bucket capacity
New buckets start at 0/50, 0/100 once your clamming skill reaches 10 (Bucket Mastery I), 0/150 at 20 and 0/200 at 30. From skill 10 the "bucket breaks easily" warning for 200 ponze buckets is no longer shown. The skill is read from skill-up messages; if the addon has not seen one yet, set it with **/hxiclam skill <value>**.

## Multiple characters
Settings, the bucket and logs are saved per character. Each character also writes a summary to logs/activity/characters.txt, shown in the Characters tab (and optionally in the window) so you can see every character's skill, bucket and lifetime profit from any of them.

## Sounds
Pick the dig ready sound and its volume (0-100%) in the General tab. It plays even while the window is hidden. Any .wav file added to the tones folder shows up after pressing Refresh Sounds. Lower volumes are played from a scaled copy saved in the cache folder.

## NPC sell prices
When you pick an item to sell at an NPC vendor, the price the NPC pays for one is saved and that item's price in the Item Price list is updated automatically (General tab > NPC Sell Prices to turn it off or limit it). A chat line tells you when a price changes.

## Pricing
Pricing for items is listed in the configuration window under the Item Price tab. Make sure the format is as follows:

**Format:** itemname:itemprice

**Example:** pebble:100

This would price pebbles at 100g. Write the item name in lowercase exactly as it appears when you find it (spaces in the name are fine, e.g. tropical clam:5227), with no commas in the price.

Changes made in the tab apply right away. **/hxiclam update** or **/hxiclam update pricing** applies them again if a price looks wrong.

## Weights
Weights for items are listed in the configuration window under the Item Weight tab. Make sure the format is as follows:

**Format:** itemname:itemweight

**Example:** pebble:7

This would set the weight for pebbles at 7 pz. Write the item name in lowercase exactly as it appears when you find it (spaces in the name are fine, e.g. tropical clam:20), with no commas in the weight.

Changes made in the tab apply right away. **/hxiclam update** or **/hxiclam update weights** applies them again if a weight looks wrong.

## Questions
If you are having issues or have any questions you can try the [Wiki](https://github.com/jimmy58663/hxiclam/wiki "HXIClam WIki").
My contact info is listed in the Wiki also for anything that you still need help with.
