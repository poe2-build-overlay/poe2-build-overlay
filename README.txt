PoE 2 Build Overlay
===================

A small always-on-top window that shows your build guide while you play Path of Exile 2.
It never touches the game. It only reads the log file the game writes on your PC.

SETUP (once)
0. Right-click the zip you downloaded > Properties > tick "Unblock" (if it's there) > OK.
1. Right-click the zip > Extract All. Put the folder somewhere it can stay (e.g. Documents).
2. Double-click Install.vbs. It adds a desktop shortcut and starts the overlay.
   If Windows warns about the file, click "More info" > "Run anyway".
   The first time, the overlay has no guide in it. A setup box works out who you're playing from the
   game's log (or asks your class), asks "Have you got a build in mind?", then walks you through
   getting one, one small step at a time.
3. In PoE 2, set Display to Windowed Fullscreen, or the overlay can't show on top.
   Clicking the overlay doesn't take you out of the game. The exception is a box you type in (resistances, money,
   pasting a build): that needs the keyboard, so in plain Fullscreen the game minimises while you type.
   In Windowed Fullscreen it never minimises.

UPDATES
The overlay checks its GitHub page when it opens. When there's a newer version, an "Update ready" card shows at the top.
Press "Update now" and it downloads, swaps itself and reopens. Your guides, ticks and settings are never touched.
It only downloads from https://github.com/poe2-build-overlay/poe2-build-overlay and sends nothing about you.
Changed your mind? LOOK > "Go back to version ..." undoes the last update. LOOK > "Check for updates" looks right now.

USING IT
- Alt+F6          hide / show
- LOOK                  see-through mode (outlined text, no background) and fade more / less
- GUIDE                 opens the BIG GUIDE: a large window for your second monitor that spells out
                        every step (what to click, where gems come from, what words mean).
                        It remembers where you put it and opens again next time.
- the arrow button      shrink to a tiny box (press the arrow again to open it)
- the yellow cross (top left)  drag it to move the overlay; drag the bottom-right corner to resize
- yellow name, top left pick a build (remembered per character), or import a new one
- AUTO · ACT button     follows your act on its own; click to pick an act by hand
- Starting it again while it's open just brings it to the front.

THE MAIN PAGE (Now tab): only what you need right now
- Out questing: the bonus in this zone you shouldn't leave without, and your next tree point.
- Points to spend: shows the tree picture until you've spent them, then it goes away.
- In town: the next gem to cut, and which zone to go to next. Press "Done that, next" if it's wrong.
- Bonuses get ticked by themselves when the game's log shows you got them (mostly passive points).
  The rest you tick with "Got it".
- Gear is on the Gear tab. The only gear line here is a warning in town when your weapon is getting weak.

POINTS AND PRIORITIES
- Passives tab: your three kinds of points (passive, ascendancy, weapon set) shown separately, with the next
  few tree picks in order.
- Gear tab: "Stuck on a boss? Fix in this order" ranks each gear slot with a rough share, the stats to aim for,
  and your own piece in green, amber or red with its item level.

CHECKING ITEMS
- Scores are weighted for your build: damage, life and movement speed count most, resistances a lot, the rest
  a little, and Strength, Dexterity and Intelligence barely count (they only matter when you are short of what
  an item or gem needs). A resistance you already have 75% of from other pieces counts for almost nothing.
- Ctrl+C on a piece you are wearing (mouse on the slot in your inventory) saves it as yours, so new finds are
  compared with it. If it didn't notice, press "I'm wearing this" on the item card.
- Ctrl+C on an item gives a plain answer: upgrade, skip or worth crafting, with what each stat does for your build.
- Shopping: the Gear tab has a "Copy shop search" button. Paste it into the vendor's search box to light up
  the items worth a look.
- Don't want to press Ctrl+C? LOOK menu > "Read items when my mouse rests on them". In towns and hideouts the
  overlay then takes a picture of your screen when the mouse stops on an item and reads the tooltip.
  It only looks at the screen. GGG has no written rule on this and never approves any tool, so it's your choice.

GEMS
- The Orbs tab says what runes, essences, jewels, orbs and the other odd bits do, what each goes on, and whether
  to use it now or save it. Ctrl+C on one in your bag or stash gives the same answer. Ctrl+C on a piece of
  gear also says which orb comes next for it.
- The Gems tab shows one block per skill with its support gems under it. A tick = the overlay knows you have
  it, an empty circle = it doesn't know. The top of the tab says what to make from an uncut support gem.
- Can't use a gem? Press "Short of Strength / Dexterity / Intelligence" at the bottom of the tab and item
  scores count that stat properly until you press it again.
- Each gem says if it's a skill gem, a spirit gem (passive, uses Spirit) or a support gem, and which level of
  uncut gem a support needs. Ctrl+C on an uncut gem in your bag tells you what to make with it.

MY GEAR (Gear tab)
- Every piece gets a score, worst first. 100% = as good as you can expect at your level. Click a piece to see
  what it's missing and what to look for.
- The weapon % is damage: how much of a good weapon's damage yours does. Other pieces are scored on the
  stats your build wants, because their real damage depends on your whole build.
- Bought something new? Put it on and use "Check all my gear again". Changed a piece you already wear?
  Just press Ctrl+C on it.

CHECK MY CHARACTER (Gear tab, or the big guide)
- "Check my gear": I tell you which piece to hover in game. Hover it, press Ctrl+C, and I move on
  to the next one (Weapon, Helmet, Body armour, ...). Then every piece gets a score. Click one
  to see what to look for: the stats from your guide, vendors in town during the campaign,
  and the in-game trade market (press / in game, pick the item type and use the stat filters).
- "My money": type how many Exalted, Divine and Chaos Orbs you have (or hover a stack in your stash
  and press Ctrl+C to fill it in). Type what a Divine and a Chaos are worth in Exalts. I then tell you
  how much one item should cost at most.
- "My resistances": press C in game and type your Fire, Cold, Lightning and Chaos numbers.
  I then tell you which ones are too low.
- Love an item the overlay doesn't rate? Click it, press "Happy with it, stop scoring" and it stops nagging.
- Weapons: melee and bow weapons are judged by damage per second for your level and act (a weapon
  that was fine in Act 1 gets flagged as weak later). Caster weapons are judged by their spell stats.
- Gems: the game doesn't share your Skills window, so tick gems yourself ("I have this set up").
  The overlay never buys, messages or opens the trade site itself.

WHAT IT KNOWS BY ITSELF (from the game's log)
- your character, level, act and zone
- if you're under-levelled for the area
- which passive tree notables you've taken (marked IN GAME)

GEMS AND GEAR
The game doesn't share these with outside apps. Hover a gem or item in game and press Ctrl+C:
(the overlay only looks at the clipboard right after you press Ctrl+C, never on its own)
gems in the build get ticked, and gear gets a good/weak check (weapons show damage per second).
You can also tap any row to tick it yourself.

BUILDS
Each build is a .json file in the "builds" folder. The folder starts empty and the first-run setup fills it.
Warriors can also pick a built-in example in that setup: Spud the King's Rolling Slam Warrior (Titan)
levelling guide from Mobalytics.

To add or change a build later (step by step):
  1. In the overlay, click the yellow build name at the top left, then "Import a build...".
  2. Press "1. Find a build". It opens https://mobalytics.gg/poe-2/builds in your browser.
  3. Click a build for your class. On the right of the guide find the box "Build Planner Export".
     Press "Download Build File", then the yellow "Download Build File" button that pops up.
  4. Back in the overlay box press "3. Choose build file..." and pick the file it just saved
     (it's in your Downloads folder). Done.
  Some guides also have a "Path of Building Code" box with "Copy Code". You can paste that
  code (or a pobb.in link) in the import box instead and press Import.
The new build is used for the character you're playing. Click the yellow name any time to switch.

THE GAME'S OWN BUILD PLANNER
The overlay also saves your build into the game's Build Planner folder
(Documents\My Games\Path of Exile 2\BuildPlanner), named "Overlay - <build name>".
Load it in the game's Build Planner and the game lights up the passives and gems for you.

IF SOMETHING GOES WRONG
If the overlay closes or a build won't import, send the file "overlay-error.log" from this
folder to whoever gave you the overlay.

If it says it can't find your game, start PoE 2, or press "Find my game" on the Now tab and pick
Client.txt (in the game folder, inside "logs").

GUIDE'S GEAR LIST (better gear advice)
- Guides show an example item, but the written gear list is what matters.
  Copy it from the guide page (lines like "Amulet: +Level of Chaos Skills -> Maximum ES -> Spell Dmg")
  and paste it in the box on the Gear tab, then press "Save gear list".
- "Match how many": 1 = only the most important stat, 4 = the top four.
  "Look for" then lists exactly those stats, best first.

GEMS IN THE SKILLS WINDOW
- The game won't Ctrl+C gems in the Skills window (G). So when Ctrl+C copies nothing,
  the overlay takes one picture of the game screen and reads the gem names (Windows' own text reader).
  Skill names show in the window. Support gems only show their name when your mouse is on them,
  so hover each support gem and press Ctrl+C. You can always tap a gem row to tick it too.

FINDING BETTER GEAR
- Press / in game to open the trade market. Pick the item type, then use the stat filters for the stats under "Look for".
  The overlay can't click or type in the game (that would break GGG's rules), so you set the filters yourself.
- KEEP YOUR RESISTANCES: "Look for" includes the resistance you're missing, and tells you if the old piece gives resistance the new one also needs.
- Armour type: helmet, body, gloves and boots should be the type your build wears (Energy Shield, Evasion or Armour).
- Spell damage: wands, staves and foci have MORE Spell Damage, not increased. The trade filters list it more than once. If nothing shows up, pick the other one.

SHOW / HIDE
- Press Alt+F6 to hide the overlay, press it again to bring it back. Pick another key under LOOK, or click the Alt+F6 label at the bottom. Ctrl+Shift+B still works too.
- Alt+F6 does nothing? Another app uses it. The label at the bottom shows the key that works.

TREE PICTURE
- The Passives tab (and the Now tab when you have points to spend) shows the part of the passive tree you need. Gold = points you have, blue = where to go, white ring = click this one next.

SECOND SCREEN
- Press GUIDE. HOME shows where you are, the bonus you shouldn't leave without, and your next tree point.
- REWARDS lists every permanent campaign bonus. Tick the ones you have (saved per character). Zone tips need the game in English.
- GEMS, GEAR and PLAY have the details.
