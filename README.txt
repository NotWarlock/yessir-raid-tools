Yessir Raid Tools  v1.2.2
(formerly "WoW Forever Raid Planner")

Open with /yrt or /yessir.

INSTALL
  Copy the YessirRaidTools folder into  World of Warcraft\<version>\Interface\AddOns\  and restart the game.

PAGES
  (Names: "FirstName LastName" is supported everywhere - plan string, group editor, invites, export.)
  Plan          Browse the plan imported from the Google Sheet, apply groups, invite missing players.
                Scroll down for "Your group": every player in the selected raid with an editable name (fix a
                name to match the character in game, press Enter), their status, and anyone in your group who is
                not in the plan. Renames are kept until you import a new plan.
  Gear          Inspects the people in your group (works at any distance) and lists who is missing
                enchants. Left: everyone, most missing first, with the slots named. Right: all gear slots of the
                selected player with the item and its enchant (hover an item for its tooltip). Press "Scan group",
                then "Scan the rest" for anyone who did not answer. "Check enchants on" chooses which slots count
                (turn off Head, Shoulder, Legs and so on if they are not enchantable in your game). Off hand counts
                for weapons and shields, Ranged only for bows, guns and crossbows. /yrt gear [scan|report]
  Versions      Raid leader or assistant only: "Check group" asks every Yessir Raid Tools client in your group to report
                its version (they answer on the group channel, only to a leader or assistant). Shows who is up to date,
                who is older than the newest seen, and who has no addon. "Print to chat" lists them.
                "Announce in" posts the result to a chat channel (Guild by default; Officer, Raid / party or Say) as lines
                naming who has no addon and who is out of date. /yrt version [check|report]
  Buffs         When a ready check starts, a small popup lists which raid buffs you are missing: Stamina, Intellect,
                Stats, Spirit, Shadow Protection, paladin blessing, Well Fed, flask (each can be switched
                off; Shadow Protection starts off). Buffs are matched by spell id and by English buff name, so any
                rank counts. Add your own buffs by spell id on the page. The popup stays only while the ready
                check is up (it closes when you answer or the check ends; a buff you gain meanwhile flips from MISSING to ok) and only appears when something is missing unless you turn on "show even when nothing is
                missing". /yrt buffs [test|report]
  Profiles      Save your settings under a name and choose a profile for each character. A profile keeps window,
                pinned note and map, invite, combat log, sharing, gear and John Cena settings (not plans, notes or
                maps). The chosen profile loads when that character logs in and is saved when you log out or press
                Save. To share one profile across characters, log in on each and pick it. /yrt profiles
  Whisper invites  Players whisper a keyword (default: inv, invite) and are invited automatically.
                   Choose exact or whole-word matching, who may use it (guild / anyone / people in the plan),
                   a size cap, an auto-reply and whether you are told in chat. Off by default.
                   /yrt whisper on|off
  (Pinned notes and maps each have a small Lock button in their title bar. The text note and the visual note lock separately.)
  Notes         Write text notes and send them to your group, guild or one player. Codes:
                   {star} {circle} {diamond} {triangle} {moon} {square} {cross} {skull} or {rt1}-{rt8}
                   {spell:ID}   {c:ff8800}coloured text{/c}   Player names in your plan or group get class colours.
                   The "Show on screen" switch shows a note in a movable window you can resize from its bottom right corner.
                   Its look and when it shows are under Settings > Pinned note window (font size 6-72, alpha,
                   background alpha, scale, text align, outline, frame strata, lock, hide outside group / outside
                   raid / in combat, reset position and size). Setting the background alpha to 0 also removes the border.
  Visual notes  Draw on a raid map: freehand, lines, arrows, circles, boxes, text, raid icons and tank/heal/dpl chips.
                   Pick a map (dungeon and raid maps the game has art for, your current location, or a blank grid),
                   or use "Raid / boss": every known Forever raid boss (Barrow Deeps, Hyjal Summit, Onyxia's Lair)
                   and the classic raids still in the client (Molten Core, Blackwing Lair, Zul'Gurub, both Ahn'Qiraj
                   raids, Naxxramas). It selects that raid's in-game map and names the note after the boss.
                   The game has one map per raid, not one per boss room, and the Forever raid maps were not in the
                   beta client yet, so until they are you get a blank grid (a note on the map says so).
                   choose a floor if the map has several, then Send. The "Show on screen" switch shows the map on your screen in a
                   movable window you can resize from its bottom right corner (it keeps the map's shape); it follows the
                   same Pinned note window settings as text notes. Right-click removes an item.
                   Export / Import gives a text string (YRTV1~...) you can paste anywhere.
                   Your own images: copy a .tga/.blp into Interface\AddOns\YessirRaidTools\Maps and add a line
                   to ns.MapRegistry in Maps.lua (an example is in the file).
  Addons        Top: addons built into YRT, each with an on/off switch and a Test button. "John Cena Level" is the
                first (plays the John Cena theme and pulses his picture on level up; OFF by default, switch it on from this page; its files are
                in the Media folder, credits in Media\CREDITS.txt). Its Options button: celebrate GUILD level-ups too (the
                guild roster is checked about every 30 seconds; the first check only records levels). A popup shows
                who levelled and the level they reached, 30 px from the top of the screen (adjustable). Anti-spam:
                every guild level-up joins a queue and the celebrations play back to back (at least 5 s apart, never
                overlapping the sound; default 10 s; queue holds 30), a maximum per hour (up to 300, default 30; extras
                are dropped), and several level-ups close together share one popup. Sound volume 0-100% (below 100 the master volume is lowered while it plays). It plays in combat too. When YOU reach level 60 it plays
                once more and then switches itself off (Options > "Switch off when I reach level 60").
  Import/Export Plan string from the sheet's Addon Export tab; roster export for the sheet's Roster tab (Character in A, "Class - Spec" in B; only your own spec is known).
  Settings      Four tabs: Combat log, Notes and sharing (one row per kind of sender - leaders and assistants, my group, group and guild, anyone - each with its own Accept, Open page and Pin on screen switches), Pinned windows (look and
                visibility of on-screen notes and maps), Appearance (accent colour, window size).

WINDOW SIZE
  Drag the bottom right corner of the main window to resize it (it scales as a whole), or use Settings > Appearance.

COMBAT LOG
  /yrt log [on|off|status|debug]. On this client LoggingCombat() always reports OFF, so the addon never trusts
  it: it sets the state explicitly (never a toggle) and reads the game's own chat lines ("Combat being logged to
  ..." / "no longer being logged") to know the real state. If the game gives no line, the addon says the change
  was not confirmed. Clicking repeatedly is safe. /yrt log debug prints every step if something looks wrong.
  A manual on/off applies for the current instance only.

SHARING SAFETY
  Notes and maps are only accepted from the senders your Settings allow. Default: group leader or assistant.

KNOWN UNVERIFIED (not testable outside the game)
  Raid-group API behaviour on the Forever client, map art for Forever raids, addon-message limits during combat.
  If a raid has no map art, use the blank grid or add an image.

MEME PAGE
  Virgin tracker: picks a share of your group at random (default 90%) and posts a joke roast to raid/party,
  guild or say. "Roll (only show me)" previews, "Roll and post" sends it. /yrt virgin, /yrt virgin roll, /yrt virgin post.
  Guild deaths: everyone running the addon announces their own death to the other addon users in the guild. You get
  an optional chat line, the "oh no" sound and a deaths leaderboard. "Sound Level" picks how loud the sound is
  (Soxxii, Classic, Classic+, Classic++ (default), Grandpa, Benjamin?); the game's master volume is raised to full
  while it plays and put back afterwards. Optional roast or condolence posts to guild chat (off by default; turn on
  for one or two people only, the others skip a death that is already posted). Posters take turns, one post per 6
  seconds overall. 50 roasts and 50 condolences, tone selectable, plus up to 20 custom lines (optionally for one
  player; {name} and {n} work). In your party or raid a roast is sometimes the "healer conspiracy" line.
  Only addon users are counted, from install. During a boss fight the message waits for the fight to end.
  /yrt deaths [list|post|test].

TIMERS AND BATTLE RES (Timers page, and the Battle res page under Raid day)
  Pull and break timers: /pull 10, /break 5, /pull cancel (also /yrt pull ...). Leader or assistant starts one;
  group members with the addon see it. Optional raid chat countdown. If BigWigs, DBM or another addon already owns
  /pull or /break, ours is chained onto theirs.
  Voice countdown: recorded clips 5-4-3-2-1 (and a "pull now" call for voices that have one), in the same six Sound
  Levels as the death sound (Sounds/<voice>/<level>/). Pick a voice (Chartdown, Gildown, Doofdown, Facedown) or "Mix them all" for a random
  voice on every number. Test voice plays 5 to 1. Add a voice: cut the clips for each level and add a line to
  T.VOICES at the top of Timers.lua.
  Break picture: a picture under the break timer. Pick one, Random each break (never the same twice in a row; one
  is a roughly 3% rarity) or none. Add your own: put a .tga (64, 128, 256 or 512 pixels, power of two) in Media/ and
  add a line to T.PICS at the top of Timers.lua.
  Battle res tracker: a resizable Rebirth icon listing, by name, the druids in your group who can cast it now.
  Greyed out when no druid is ready or there are none. Drag to move, drag the corner to resize, Lock position,
  Reset position and size. Hover for every druid's cooldown (not in combat). Cooldowns come from spell cast
  events and reset after every boss.

OTHER PAGES
  Groups: save the current raid group layout by name and apply it with one click (leader or assistant).
  Loot: log of drops from your group (quality filter, default Epic). Optional post to chat. /yrt loot, /yrt loot post.
  Fights: pulls, kills, best time and first kill per boss and difficulty. /yrt fights, /yrt fights report.

OUT-OF-DATE NOTICE
  Shortly after login the addon says hello on the guild channel (and to your group when you join one) with its
  version. A client that sees a newer version prints a note once; one that sees an older version whispers its
  version back so that player gets the note. /yrt version notify turns the notices on or off.

NOTES QUICK INSERT
  Notes page: raid icon buttons and an "Insert player..." picker (searchable, class coloured) put the code at your
  cursor. Players are inserted as {c:colour}Name{/c} so the colour survives for people who are not in your plan.

Version history: see CHANGELOG.txt.
