# ⚔️ Mix It Up Dungeon Raid

A chat game for Twitch streamers who use **Mix It Up** and **OBS**. Viewers join raids, fight bosses, go on adventures, collect gear and climb the leaderboard. Everything shows on stream as a paper-cut-out overlay.

## 📦 Download

1. Click **[Releases](../../releases/latest)** (or the newest version on the right side of this page).
2. Scroll down to **Assets** and click **`MixItUpDungeon.zip`**.
   - **Don't** download *Source code (zip)* or *Source code (tar.gz)*. Those aren't the game package, and the installer won't work from them.
3. *(Optional but smart)* Check the fingerprint. Under **Assets**, GitHub shows a **sha256:** code next to `MixItUpDungeon.zip`, and the release note lists it too. In File Explorer, open your **Downloads** folder, click the address bar, type `powershell` and press **Enter**. In the blue window, type `Get-FileHash MixItUpDungeon.zip` and press **Enter**. The long code under *Hash* must match. If it doesn't, don't use the file.

> 🛡️ Only download the game from this page. Never run a copy that someone sends you in chat or a DM. A changed copy could run anything on your PC.

## 🛠️ Install (first time)

1. **Unblock the zip:** right-click `MixItUpDungeon.zip`, then click **Properties**. At the bottom, tick **Unblock** and click **OK**. If there's no Unblock box, that's fine.
2. Right-click the zip, click **Extract All...**, then click **Extract**.
3. In the folder that opens, double-click **`START HERE - Setup Checklist.html`**. It walks you through everything, step by step.
4. Double-click **`Installer and Updater`**. It copies the game into your **Documents** folder.
5. Follow the checklist: turn on Mix It Up's Developer API, import the 5 commands, add the overlay to OBS, and test with `!raidreset test`.

If Windows blocks the installer (Smart App Control), **don't** turn Smart App Control off. The checklist's section *"If Windows blocks the installer"* shows how to copy the folder by hand instead.

## 🔄 Update to a new version

1. Download the newest `MixItUpDungeon.zip` from **[Releases](../../releases/latest)** (under **Assets**, as above).
2. Unblock it, extract it, and double-click **`Installer and Updater`**.
3. Close Mix It Up and OBS when it asks. Your settings (`config.txt`), heroes (`players.txt`) and Neocities key are kept.
4. Notepad opens **`UPDATE - what to do.txt`**. Do the steps in it. Usually you only restart Mix It Up and refresh the overlay in OBS. If it says to **import a command again**, delete that command in Mix It Up and import the named file from the `mixitup-commands` folder.
5. Always restart Mix It Up after an update.

Every change is listed in `CHANGELOG.md` inside the zip.

## ❓ Help

- Open `START HERE - Setup Checklist.html` and look at **Troubleshooting** near the bottom.
- In chat, `!raidreset diag` runs a health check and `!raidreset test` runs the self-test.
- Still stuck? Ask in the Discord where you found this link.

## 🔑 Your keys stay yours

The zip never contains anyone's Neocities API key or passwords. If you set up the optional stats website, you put **your own** key in your own `config.txt`. Never share that file.
