# Yessir Raid Tools

A World of Warcraft Forever raid-leading addon for our guild. Import the raid plan from the raid sheet, sort groups, invite, share notes and maps, and keep the raid day running.

Open it with `/yrt` or `/yessir`.

## Install

1. Download the latest `YessirRaidTools-vX.Y.Z.zip` from the guild Discord release channel.
2. Unzip it and put the `YessirRaidTools` folder in `World of Warcraft\<version>\Interface\AddOns\`.
3. Restart the game, or `/reload`.

## What it does

- **Plan**: import the plan string from the sheet's *Addon Export* tab, apply groups, invite missing players.
- **Notes and maps**: text notes with raid icons and class colours, and drawn map notes. Send them to your group, guild or one player, or pin them on screen.
- **Raid day**: pull and break timers with voice countdowns, a battle res tracker, a ready-check buff reminder, an enchant and gear check, loot log, boss fight history, group layouts.
- **Whisper invites**: players whisper a keyword and are invited automatically (off by default).
- **Combat log**: turns logging on and off for you when you enter raids.
- **Versions**: shows who in the group has the addon and who is out of date.
- **Extras**: John Cena level-up celebration, guild death announcements, the virgin tracker, profiles.

## Slash commands

| Command | What it does |
| --- | --- |
| `/yrt` | Open or close the window |
| `/yrt settings` | Settings |
| `/yrt import [string]` | Import a plan (opens the Import page without a string) |
| `/yrt export` | Roster export for the sheet |
| `/yrt raid <n>` | Select raid *n* from the plan |
| `/yrt apply [n]` | Apply the raid's groups to your group |
| `/yrt invite [n]` | Invite players from the raid who are missing |
| `/yrt moves [n]` | Print the group moves needed |
| `/yrt bench` | Print the bench |
| `/yrt groups` | Saved group layouts |
| `/yrt notes` | Text notes |
| `/yrt visual` | Map notes (also `map`) |
| `/yrt whisper [on\|off]` | Whisper invites |
| `/pull [seconds\|cancel]` | Pull timer (also `/yrt pull`) |
| `/break [minutes\|cancel]` | Break timer (also `/yrt break`) |
| `/yrt brez` | Battle res tracker page |
| `/yrt buffs [test\|report]` | Ready-check buff reminder |
| `/yrt gear [scan\|report]` | Enchant and gear check |
| `/yrt loot [post]` | Loot log, or post the last boss's loot |
| `/yrt fights [report]` | Boss fight history |
| `/yrt log [on\|off\|status\|debug]` | Combat logging |
| `/yrt version [check\|report\|notify]` | Addon versions in your group |
| `/yrt addons` | Built-in extras (John Cena Level) |
| `/yrt profiles` | Settings profiles |
| `/yrt virgin [roll\|post]` | Virgin tracker (also `meme`) |
| `/yrt deaths [list\|post\|test]` | Guild death board |

An unknown command prints the full list in chat.

## Repository layout

```
YessirRaidTools/        the addon (this folder is what goes in AddOns)
  Core/                 startup, window, widgets, import, comms
  Features/             timers, notes, maps, buffs, gear, loot, ...
  Pages/                one file per window page
  Media/  Sounds/       pictures and countdown / death sounds
tools/post_release.py   builds the zip and posts it to Discord
CHANGELOG.md            version history
```

## Releasing (for Z)

Bump the version in `YessirRaidTools.toc`, add a `## vX.Y.Z` entry to `CHANGELOG.md`, and push to `main`. A GitHub Action builds the zip and posts the changelog and the zip to the Discord release channel. Setup is in `tools/post_release.py`.
