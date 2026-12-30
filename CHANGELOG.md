# Changelog

Newest first. Versions 0.5.7 and earlier were the first public builds.

## v1.9.4

Loot council: the Corrupted tier tokens (Helm, Pauldrons, Chestguard, Leggings, Boots, Gloves of the Warden, Sentinel and Harbinger) now show how many pieces of your class set you would have with them, 1P to 6P. Set pieces you wear or carry count, and so do tokens of yours still in your bags. The count also adds the other tokens you have bid on, and changes as you answer.

Loot council: a token for a class that is not yours says "Not for your class" and is hidden with the other items you cannot use. If you already have the piece in that slot, worn or in a bag, the window says so instead of the count. The council sees the piece count in a SET column, as "5P / 6P" when a raider bid on several pieces of the same set.

Loot council: items you cannot use are hidden from your answer window, judged by armor type, weapon type and the class line on the tooltip. A button shows them again. If one slips through, /yrt lmuse with the item link shows what the check sees.

Dong bonuses can now be negative, down to -99, to shrink someone.

## v1.9.3

Fixed: starting a pull with BigWigs or DBM installed could repeat the pull countdown over and over until the game stopped it with an error. A pull now starts once.

## v1.9.2

New: boss room maps for the Forever raids. In the Visual note raid / boss picker, each Barrow Deeps, Hyjal Summit and Onyxia boss with a drawn room now loads its own top-down room map. They are also in the map list. Umbrinoth is added to the Barrow Deeps bosses.

New: an Innervate tracker for healers. It works like the battle res tracker: an icon lists the druids who can cast Innervate, with their cooldowns shared between YRT users, also during combat. It only shows while your role is healer. Settings are under Raid day, Innervate (or /yrt innervate).

Loot council: in roll mode, raiders now see the roll window only when the loot master starts a roll, and only the item being rolled for. The alert sound plays at that moment.

Loot council: auto-loot stays quiet when you are not the master looter, and its chat messages only show when you turn debug on for the session.

Fixed: an error that could repeat many times during fights that hide guild chat text (the roast listener in Deaths).

## v1.9.1

New: an Innervate tracker for healers. It works like the battle res tracker: an icon lists the druids who can cast Innervate, with their cooldowns shared between YRT users, also during combat. It only shows while your role is healer. Settings are under Raid day, Innervate (or /yrt innervate).

Loot council: in roll mode, raiders now see the roll window only when the loot master starts a roll, and only the item being rolled for. The alert sound plays at that moment.

Loot council: auto-loot stays quiet when you are not the master looter, and its chat messages only show when you turn debug on for the session.

Fixed: an error that could repeat many times during fights that hide guild chat text (the roast listener in Deaths).

## v1.9.0

Loot council: as master looter you can now loot automatically to yourself, or to a character you pick. Epics are included, and a switch keeps them for the council. If an item can't be given, the chat tells you why. /yclc autoloot shows what the game reports and /yclc autoloot debug explains each item.

Loot council: loot from several corpses piles up on one list. "Add all loot at once", /yclc add all and /yclc addall put everything in the loot window and your bags into the session in one go, also while a session is running.

Loot council: a new "Loot to hand out" window lists who still has to be given what. Trade with one click, or let YRT open trades when the winner is close. All items owed to one player go into one trade. Open it with /yclc owed.

Loot council: the item list in the council window scrolls, and items you have answered leave your answer window (a button brings them back).

Battle res: druids now share their cooldown during combat as well. Their client reads its own cooldown every second and sends changes at once, with a refresh every two minutes and a request when you join or reload. Everyone needs this version for it to work.

## v1.8.2

Maintenance build, no changes.

## v1.8.1

Countdown voices: if DBM is installed, you can use its countdown voices (the one you use in DBM is now the default). Without DBM the voices that come with the addon are used. /yrt pull voices shows what DBM offers.

Break pictures are now off by default. Pick one on the Timers page.

## v1.8.0

New font picker in Settings: fonts that come with the addon, plus fonts from other addons that the game can load.

Raid Groups is now a draft: arrange the groups and the order inside each group, then press Apply groups to raid. Moves are much faster than before. There is a "keep the raid arranged like this layout" switch in both views, and /yrt groups move <name> <1-8>.

New on the Invites page: promote players to assistant automatically (by name or guild rank, with a demote all button), and accept "request to join group" from players who are allowed to invite themselves.

Battle res tracker: druids share their Rebirth cooldown with the group and report again after every fight, so it shows who is available again.

Pull and break timers now work with DBM and BigWigs in both directions (switch on the Timers page).

Fixes: /yclc add now adds the item and reads item links in every format. Auto combat log re-checks and starts when it should. Raid Groups recognises leaders and assistants and shows errors. Names show first and last name on the Raid Groups page and the battle res tooltip. Overlapping text on the YCLC row of the Addons page.

## v1.7.0

New YCLC: Yessir Corrupt Loot Council (Addons page, on by default): loot council for 20 and 40-man raids, rolls for 10-mans, set by raid size. Raiders answer in a window with a note per item, the council votes, and awards go through master loot. A roll-off can roll for picked raiders in raid chat, and items from your bags can be handed out by trade. The loot history is kept per day, searchable, and shared between guild ranks 0 and 1. More than one disenchanter can be listed. Commands start with /yclc.

Raid Groups: new live raid view. Click a player, then another player to swap or a group to move them.

Battle res tracker: Rebirth now counts its full 30 minute cooldown, and casts are matched to the right druid.

Raids are now fully silent: deaths in a raid group or during a boss fight are no longer announced to the guild, and none are sent when the fight ends.

Attunement reminder banner: cleaner layout (Dismiss no longer overlaps, objectives listed one per line), and a way to send yourself the reminder any time.

Fixes: names shown as first name or first and last name are now treated as the same player.

## v1.6.0

New Leadership page, Attunements: see how far each guild member has got on the Onyxia and Molten Core attunements, and send a reminder banner to anyone who is behind.

The whole Leadership section is now only shown to guild ranks 0 and 1.

New Settings > Sound tab: pick the sound channel or turn all addon sounds off. The addon no longer changes your game master volume.

Raids are now silent: no death sounds or announcements while you are in a raid.

Visual notes: much smoother drawing, and a popup when the raid leader sends you a new note.

Fixes: the Settings error is gone, and Deaths/hr ignores players under level 50.

## v1.5.5

New Deaths/hr report on the Meme page (Deaths/hr tab): everyone with a death total and /played time is ranked by deaths per hour, and the whole list is shown, not just a top ten. Players under 1 hour played are left out.

Guild specs: your own spec is now detected automatically and shared with the guild in the background (out of combat only). You can pick it yourself, and guild leaders can click a roster row to set someone's spec.

Battle res tracker: druid names can be hidden or moved, and clicking the icon calls the next druid.

New lines for #dong, #longdong and #widewang.

Pinned notes now sit behind other frames by default. The guild version check and spec answers now reach guildmates outside your group.

## v1.5.0

Battlegrounds no longer count as deaths. The death sound is silent while you are inside a battleground (the Test sound button still plays it). A death inside a battleground is not announced, not roasted and not counted, and the leaderboard total is now the Statistics page "Total deaths" minus the "Deaths in <battleground>" statistics (45 total with 7 in Warsong Gulch shows 38). `/yrt deaths stat` shows the breakdown. This also stops the pile of late roasts people got when they left a battleground and their addon had missed the first one during the loading screen.

New Leadership page, "Guild specs" (`/yrt specs`), for officers and the guild master. It lists the guild roster with character name, level, rank, class, main spec and secondary spec, and has a Copy list button that gives tab-separated text you can paste into a spreadsheet. The main spec is the one whose best talent tree has the most points; the other talent set is the secondary. Specs come from your own character, from inspecting your group (Inspect my group), and from asking the guild (Ask guild for specs): guildmates running the addon answer privately to you, and they can switch sharing off on the page. Guildmates without the addon who are not in your group cannot be read, and show blank. `/yrt specs debug` prints what the game's talent API returns, and `/yrt logs specs` shows the activity.

The deaths leaderboard on the Meme page now lists every player who has died, not just the top ten (the page grows as the list does). Posting the board to guild chat still shows only the top five.

Officers and the guild master can give a character a permanent bonus to their #dong length and/or girth. There is a new "Dong bonuses" page under Leadership (add, update and remove, plus a list of everyone with a bonus), and the same works by command: `/yrt dongbonus <name> length|girth|both <percent>` (for example `/yrt dongbonus Bob both 5`), `/yrt dongbonus <name> remove`, and `/yrt dongbonus list`. Every addon applies the bonus when it measures that character, so whoever answers gets the same boosted size, and nothing about it appears in chat. The bonus is shared with the guild automatically, and is only accepted from officers.

## v1.4.6

The Versions page can now check the whole guild: press Check guild (or type `/yrt version guild`) and everyone online with this version or newer answers with their version. It tells you if you need to update yourself. When the check finishes, every player who answered with an older version gets a popup near the top of their screen telling them to update (a private addon message, nothing appears in chat, and nobody is told twice within 30 minutes). Guildmates on an older build cannot answer, so they show as "no reply" until they update.

The debug logs are now separate, one per feature, so a problem in one place is not buried under another's lines: `/yrt logs` lists them (guild deaths, dong, virgin tracker, versions), `/yrt logs <name> [lines|clear]` shows or clears one. `/yrt deaths log` still works.

Fix for many addons answering the same #dong or !virg: when an addon hears no claim from anyone else even though several guildmates are online (for example while a fight is blocking addon messages), it now spreads its answer over a few seconds so the first answer in chat silences the rest. Claim messages also skip ahead of long transfers waiting in the send queue. Players on older versions can still answer a repeat, so everyone needs to update.

The private reminder when you repeat a dong command in the same hour now says how many minutes until you can use it again.

## v1.4.5

New "Dong averages" tab in the Meme page: a leaderboard of everyone's average #dong, with their average length, average girth and how many results are behind it. You can sort it by length or girth. It builds up as the guild's #dong answers appear, addons share their data with each other, and after you log in yours asks the guild for what you missed, so it fills in by itself (there is also a "Sync with guild" button). The history is shared only between people on this version or above, so everyone needs to update to be included.

## v1.4.4

Type `!virg` in guild chat and one addon posts the virgin list for the whole guild. After a post the whole guild waits 4 hours before it can be posted again (every addon shares the cooldown, so it cannot be spammed). It can be switched off on the Virgin tracker tab. If you type it during the cooldown you get a private message in your own chat with the time left.

New "Dong board" tab in the Meme page: a leaderboard of who has hit the rare dong results and how many times. It fills in as the guild's #dong answers appear in chat, and addons share their own counts with each other.

Adjusted how often the micro and mega dong results come up, and added a lot more comments: several different lines for every size, from compliments to insults to plain descriptions. Your line stays the same all hour.

Asking for the same dong command twice in one hour no longer gets a second public answer (your size only changes on the hour), and logging out and back in does not get around it. You get a private message with your result and how long until you can ask again.

#dong answers are more reliable: the claim window is a little longer, the winner waits a random fraction of a second and checks again before answering, a throttled answer now waits its turn instead of being dropped, and each step is written to `/yrt deaths log` to help track down a duplicate answer.

Fix for a double guild death post: a backup that had waited its turn (up to about 45 seconds when many guildmates claim a death) forgot that the draw winner had already posted, because the memory of the winner's line only lasted 30 to 45 seconds. A backup now counts any line about that death posted since the death started, however long ago, and also one posted up to 45 seconds before it even heard about the death. Everyone needs this version for the fix to fully work.

## v1.4.3

Wipe spam fix (guild death posts): during a wipe, the player picked to post could be silenced by the one-post-at-a-time rule, because seeing someone else's roast blocked their own for 6 seconds and the post was thrown away. Then every backup stepped in at the same moment and all posted at once. Now a blocked post waits its turn instead of being dropped, and backups go one at a time (the better a player's claim ranks, the sooner they step in, 4 seconds apart), so the first backup's line is already in chat before the next one's turn. Everyone needs the new version for this to fully work.

Virgin tracker now lists EVERYONE in the guild who meets the rule, not just your group (it works without being in a group). It uses the /played times every addon shares with the guild, and rolling it asks the guild's addons to refresh theirs for the next roll. `/played` is also shared when the stats-page number is unavailable and in answer to a guild request, and sending and receiving it are written to `/yrt deaths log`.

The dong meters have been tuned, and the sizes now reset at the start of every hour by the game server's clock.

## v1.4.2

Virgin tracker now uses real /played time instead of a random pick. Everyone running the addon shares their /played with the guild (about 10 seconds after login or /reload, and once an hour). In the first month after launch (4 Nov 2026), anyone averaging 10+ hours a day of /played since launch is a virgin; from 4 Dec it becomes the top 15% of /played time in the guild. Only players with the addon can be scanned. The "share of the group" slider is gone. New `/yrt virgin list` shows the ranking.

New dong meters in guild chat. Type only #dong and one player's addon answers as the inspector with that person's length and girth in one message. Type only #longdong and it answers as the inspector with that person's length, from 0.1mm to 14 inches. Type only #widewang and it does the same for girth (how far around), from a 0.5 inch pencil to a 9.5 inch soda can. Everyone is up for a new size, from a new inspector, every hour, and the reply names the inspector. The extremes (micro, massive hog dong, pencil, soda can) are MEGA ULTRA SUPER RARE, about 1 in 500 each, and the reply is flagged when one hits. Each meter has its own cooldown per person. Both can be switched off on the Meme page.

The Meme page now has tabs (Virgin tracker, Dong meters, Guild deaths, Custom lines, Leaderboard) instead of one long scrolling list.

Guild deaths, less spam after wipes: a player who hears about a death late (for example someone locked out of addon messages during a fight) now checks guild chat and stays quiet if that death was already roasted in the last 45 seconds. New `/yrt deaths log [lines|clear]` shows the last 300 debug lines (kept even with debug off, saved across reloads, with a [LOCKED] tag when addon messages were blocked) so a spam burst can be looked at afterwards.

## v1.4.1

Fix: a character showing twice on the deaths leaderboard (once as first name, once as first + last name). WoW Forever lets players show either, so every death and total message now carries the sender's full name plus a per-session id: the full name is the leaderboard row, and your own message coming back under another spelling is ignored. Players with the same first name but different last names stay separate. The board is cleared once more on first load to drop existing duplicates. Your own last death place and time are now saved on your own character and shared along with your total, so the leaderboard keeps showing them after a reload or a board reset. New `/yrt deaths name` shows every name the game gives your character (it can change with the "My Secondary Name" nameplate option).

## v1.4.0

DEATHS LEADERBOARD WILL NOW DISPLAY TOTAL DEATHS FROM STATS PAGE. Each row shows the player's total deaths from the game's Statistics page, plus the last death place and time. Players on an older addon version show deaths counted since install until they update. New `/yrt deaths stat` prints your own stats-page number. About 10 seconds after login or /reload the addon puts your real total on the board, shares it with the guild, and asks everyone else to share theirs, so the board fills in right after updating. Totals also refresh whenever someone dies. Existing last-death place and time are kept. The board is cleared once on first load of this version for a fresh start. New `/yrt deaths remove <name>` deletes one player from the board.

Also in this build: only one player posts each guild death, and custom roast lines default to starting with {name}.

## v1.3.3

New `/yrt deaths debug` switch: prints each death claim, who won, and why a post was sent or skipped, to track down missing guild death posts.

## v1.3.2

Guild deaths: only one player posts each death. Everyone who posts now sends a quiet claim with a random number the moment they hear about it, the lowest number wins, and only the winner posts. The others step in after 10 seconds if the winner never posts.

## v1.3.1

Guild deaths: "Post to guild chat" is now ON by default (players who switched it off keep it off).

## v1.3.0

Release pipeline test build: README trimmed to the overview and command list. No change in the addon itself.

## v1.2.5

Files reorganised into Core, Features and Pages folders (no change in behaviour). README rewritten. New releases are announced in Discord with the zip attached.

## v1.2.4

John Cena Level defaults set: guild level-ups off, popup off, sound and flash off for guild celebrations, switch off at level 60 off, 10 s between celebrations, 30 per hour, volume 50%, popup 30 px from the top, shown 6 s. Players who already saved their own choices keep them.

## v1.2.3

John Cena Level is back ON by default for your own level up; only the guild level-up watching is off (reset once for everyone, still switchable on the Addons page). Facedown now plays its "Are you ready" line as the pull call.

## v1.2.2

(superseded by 1.2.3) John Cena Level off by default.

## v1.2.1

Fourth countdown voice (Facedown) in the voice list and in the "Mix them all" rotation, in all six Sound Levels. No pull call.

## v1.2.0

guild release. Third countdown voice (Doofdown) in the voice list and in the "Mix them all" rotation, in all six Sound Levels. Like Gildown it has no pull call. A test now checks that every voice has every clip at every level, and that every picture and sound the addon names exists in the folder.

## v1.1.3

pre-release pass: pages are built the first time they are opened (the window opens faster); the combat-log chat hook now ignores almost every chat line at once; the battle res cast watcher drops other spells immediately; /yrt help lists every command and /yrt brez opens the Battle res page. Checked: no global leaks, no misspelled globals, no overlapping or overflowing controls (scripted layout check), all saved lists capped, all timers and event watchers stop when idle.

## v1.1.2

sidebar: Versions, Profiles and Settings moved into a new "Additional" section (Extras keeps Addons and Meme). The battle res tracker settings are now their own "Battle res" page under Raid day, and the Break picture setting has its own card on the Timers page.

## v1.1.1

the picture is now the logo in the top left corner (Media/logo.tga), and the colours are taken from it: dark umber and bark browns, a rust accent from the jacket, plus Pine and Snow accents. Rust is the new default accent (anyone on Teal, Amber or Brass moves to it once; other choices are kept).

## v1.1.0

new look: warm graphite and brass palette instead of cold blue-grey and teal; cards have an accent tab and a rule under the title; ON/OFF slot switches instead of sliding pills; outlined buttons with an accent underline; accent corner marks on the window; sidebar grouped under Planning / Notes / Raid day / Extras; display font for the logo and page titles. New accents Brass (default) and Ember; Teal is now called Verdigris. Anyone on the old default accent moves to Brass once; other choices are kept.

## v1.0.14

Timers page tidied: Break picture moved next to the break timer, voice settings (voice on/off, Countdown voice, Sound Level, Test voice) in their own card, battle res tracker below it; Test voice no longer overlaps the card edge.

## v1.0.13

second countdown voice (Gildown) and a Countdown voice selector on the Timers page: pick a voice or "Mix them all" (a random voice for every number). Same six Sound Levels. Clips moved to Sounds/<voice>/<level>/. Gildown has no pull call, so the pull call comes from another voice.

## v1.0.12

cleanup: removed unused functions and the one-time import from the old "WoW Forever Raid Planner" saved variables (WFRPDB); README tidied and the version history moved to this file.

## v1.0.11

updated Media/break1.tga (your edited version).

## v1.0.10

break pictures renamed; Random picks a new picture each break (never the same twice in a row) and "Kohler..." is a roughly 3% mega rare.

## v1.0.9

removed the Coffee and Be right back pictures.

## v1.0.8

new break picture Media/break1.tga (wide, shown at 300 px).

## v1.0.7

break picture files renamed Media/break2.tga to break5.tga.

## v1.0.6

four more break pictures.

## v1.0.5

choose the break picture (Gauntlet, the other pictures, random, or none) on the Timers page; add your own in Timers.lua (T.PICS).

## v1.0.4

a picture (Media/break.tga) shows under the break timer during breaks; switch on the Timers page.

## v1.0.3

no tooltip on the Rebirth icon while you are in combat.

## v1.0.2

the battle res tracker is now a resizable Rebirth icon (drag the corner; position and size saved) with the names of the druids who can cast it listed under it; greyed out when no druid is ready or there are none; hover for every druid's cooldown.

## v1.0.1

the battle res tracker is now always on screen when ticked (it used to hide when solo, in a party, or with no druids; "Only in a raid group" is off by default and says "No druids in your group" when empty). New "Lock position" switch and "Reset position" button; drag it to move.

## v1.0.0

release build. Full pass over every module: no global leaks (only the slash commands, saved variables and the addon-compartment hook), no per-frame scripts running while idle (timers, tickers and event watchers start only when needed and stop when done), send queue and receive buffers expire, saved lists are capped (notes, loot 300, encounter history, invite log 12, death board 300).

## v0.5.26

the voice countdown (5-4-3-2-1 and the pull call) now has the same six Sound Levels as the death sound, loud to the same levels, and raises the game master volume while it plays; the Sound Level dropdown is on both the Timers and Meme pages (one shared setting; clips in Sounds/<level>/).

## v0.5.25

the end of the countdown clip plays when a pull timer hits zero (Sounds/pull.ogg; follows the Voice countdown switch).

## v0.5.24

new recorded countdown voice (Sounds/1-5.ogg cut from the supplied clip); battle res tracker no longer runs an every-frame update (1 s ticker only while shown, cast events only while grouped); roster redraws are merged; timer bar redraws less.

## v0.5.23

default Sound Level is Classic++.

## v0.5.22

"Sound Level" picks how loud the death sound is (Soxxii, Classic, Classic+, Classic++, Grandpa, Benjamin?) and replaces the volume slider; the game master volume is raised to full while it plays.

## v0.5.21

all sound versions cut at the end of the voice (2.15 s); the old tail was only boosted hiss.

## v0.5.20

sounds trimmed to 3.72 s.

## v0.5.19

temporary sound selector (six loudness versions) with a Play button.

## v0.5.18

oh_no.ogg replaced with Z's boosted file.

## v0.5.17

earlier replacement.

## v0.5.16

dropdown menus are sized to their list (a 3-item menu is 3 rows tall, as wide as its button).

## v0.5.15

group-only zinger ("died because of the healer conspiracy to not heal them") used about a third of the time for roasts when the dead player is in your party or raid.

## v0.5.14

custom roasts and condolences (up to 20, optionally for one player only; {name} and {n} work).

## v0.5.13

50 roasts and 50 condolences. Killer tracking was tried and removed (the client's combat text could not be read reliably).

## v0.5.10

the volume slider now sets the game master volume while the clip plays (restored after), so 100% is loud even if the game is at 10%.

## v0.5.9

the clip is compressed and normalised to about -11 LUFS (far louder).

## v0.5.8

sound volume slider (default 100%, clip is louder), the chat line is now optional (off)

## v0.5.7

first public build: Meme page (virgin tracker, guild deaths), out-of-date notice, notes quick insert, Groups, Loot, Fights, Timers (pull/break, voice), battle res tracker, /pull and /break chaining, 960x700 window.
