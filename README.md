<p align="center">
  <img src="images/banner.jpg" width="760" alt="Lurk &amp; Loot, a dungeon game for Twitch chat">
</p>

# Lurk & Loot

A chat game for Twitch streamers. Viewers type `!join`, fight bosses together, go on adventures, collect gear and climb the leaderboard. Everything shows on stream in OBS as a paper cut-out overlay.

**[⬇️ Download the newest version](../../releases/latest)** · **[See the website](https://flamodungeon.neocities.org/)**

> **Lurk & Loot is the new name of Dungeon Raid.** Same game, same heroes. From v3.7.70 it runs in its own Windows program and no longer needs Mix It Up. The download is still called `MixItUpDungeon.zip`. That's correct.

![A raid: five heroes fight Sir Totally Human, three goblins in one suit of armor](images/raid.jpg)

## What's in it

- **Raids:** a portal opens about every 20 minutes while you're live. Viewers have 60 seconds to join, then the party fights a boss.
- **Eleven classes** with skill trees, and gear from Common to Relic.
- **Adventures, fishing, duels, shrines** and a town with a shop, a tavern, a smithy and more.
- **An admin panel** with a button for every mod command.
- **Extras you can switch on:** your own website with a leaderboard, a full-screen overlay for breaks, and portals for bits or channel points (Affiliates and Partners).

![The town between raids, with the shop, tavern, casino, smithy and cook](images/town.jpg)

## Download

You need Windows, OBS and a Twitch account.

1. Open the **[newest release](../../releases/latest)**.
2. Scroll down to **Assets** and click **`MixItUpDungeon.zip`**. Don't pick *Source code*: that isn't the game.
3. *(Optional but smart)* Check the fingerprint. In File Explorer, open your **Downloads** folder, click the address bar, type `powershell` and press **Enter**. Type `Get-FileHash MixItUpDungeon.zip` and press **Enter**. The long code under *Hash* must match the **sha256** code next to the file on the release page. If it doesn't, don't use the file.

> [!WARNING]
> Only download the game from this page. Never run a copy that someone sends you in chat or a DM.

## Install for the first time

1. Right-click `MixItUpDungeon.zip` and click **Properties**. Tick **Unblock** at the bottom and click **OK**. No Unblock box? That's fine.
2. Right-click the zip, click **Extract All...**, then **Extract**.
3. In the folder that opens, double-click **`START HERE - Setup Checklist.html`** and follow it. It takes about 5 minutes: install, sign in with Twitch, add the overlay to OBS, and test it.

**Windows shows a warning?** The program has no paid signature, so Windows is careful with it. The checklist's section *If Windows blocks the installer* says what to do.

## Update

- **From v3.7.70 on:** when a new version is out, the Lurk and Loot window says so. Click **Update**.
- **From v3.7.69:** double-click **Update Dungeon Raid** in your `MixItUpDungeon` folder. Then open **Lurk and Loot** from your desktop and sign in. The checklist's section *Moving from Mix It Up* shows which old commands to delete.
- **From an older version:** download the newest zip, unblock and extract it, and double-click **Installer and Updater**.

Your heroes, settings and website key are kept. Every change is listed in `CHANGELOG.md` inside the zip.

## Help

- Type `!raidreset diag` in your chat. It checks your setup and says what to fix.
- Look at **Troubleshooting** near the bottom of the setup checklist.
- Still stuck? Ask in the Discord where you found this link.

## Your keys stay yours

The zip never contains anyone's keys or passwords. If you set up the optional website, your own key stays in your own `config.txt`. Never share that file.
