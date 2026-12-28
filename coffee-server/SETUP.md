# Buy Me a Coffee unlock — setup (about 15 minutes, no Terminal)

> Quick version: **READY-TO-GO.txt** (10 copy-paste steps). The secret word, your alert email and the installer folder are already set up; installers are picked up automatically from the Drive folder that `setup` creates — no file IDs needed.

What your supporters get:
1. They buy you a coffee on **buymeacoffee.com/istreamlive**.
2. They get an email with a **one-time download link** and an **unlock code**.
3. One click downloads the right installer (Mac or Windows). The link then stops working. It can't be shared.
4. After installing, one click on **Activate** unlocks the app on **that computer only**.

Everything runs free in your own Google account. Every coffee, download and unlocked computer is a row in a Google Sheet.

---

## 1. Put the installers in Google Drive
1. Upload `Scripture Studio-x.y.z.dmg` (Mac) and `Scripture Studio Setup x.y.z.exe` (Windows) to a Drive folder.
2. **Do not share** this folder. Leave it private.
3. For each file: right-click → **Share** → **Copy link**. The ID is the long part between `/d/` and `/view`. Keep both IDs.

## 2. Make the Apps Script
1. Go to **script.google.com** → **New project**. Name it `Scripture Studio coffee`.
2. Delete what is in `Code.gs` and paste in **Code.gs** from this folder.
3. Click **＋ → HTML**, name it `Download` (exactly), and paste in **Download.html**.
4. At the top of Code.gs, fill in **CONFIG**:
   - `WEBHOOK_KEY` — make up a long secret word, for example `coffee-7Hq2-Lm9x-41Zp`.
   - `FILES.mac` and `FILES.win` — the two IDs from step 1.
   - `MIN_AMOUNT` — the smallest coffee (in dollars) that unlocks the download.
   - `OWNER_EMAIL` — your email, if you want a note for every coffee and unlock.
5. Click **Save**.

## 3. Run setup once
1. Choose **setup** in the function menu, then press **Run ▶**.
2. Google asks for permission. Click **Review permissions** → your account → **Advanced** → **Go to Scripture Studio coffee** → **Allow**.

   This is your own script asking for your own Drive, Sheets and Gmail.
3. **View → Logs** shows the link to your new Sheet, *Scripture Studio — coffee unlocks*.

## 4. Publish it as a web app
1. Click **Deploy → New deployment**, then the gear icon → **Web app**.
2. Set **Execute as:** *Me*.
3. Set **Who has access:** *Anyone*.
4. Click **Deploy**, then copy the **Web app URL**. It ends in `/exec`.

## 5. Connect Buy Me a Coffee
1. On buymeacoffee.com, go to **Settings → Webhooks** (developer area) → **Create webhook**.
2. In **URL**, paste your web app URL followed by `?k=` and your secret word:

   `https://script.google.com/macros/s/AKfy…/exec?k=coffee-7Hq2-Lm9x-41Zp`
3. Tick the events for **new coffees / donations** (and **Extras purchase**, if you sell it as an Extra), plus **refunds**.
4. Save, then press **Send test**. A row should appear in the Sheet.

## 6. Put the link in the app
In the apps project, open `src/config.js` and fill in the coffee section:
```
coffee: {
  serverUrl: 'https://script.google.com/macros/s/AKfy…/exec',   // the web app URL (no ?k=)
  buyUrl: 'https://buymeacoffee.com/istreamlive',
```
Then build the free app again (GitHub → Actions → **Build installers** → Run). Upload the new installers to Drive. If the file IDs changed, update `FILES` in Code.gs.

## 7. Test it yourself
1. In Code.gs, put your own email into `testCoffee`, then **Run ▶ testCoffee**.
2. You get the real email. Click Download, install, then click Activate.
3. Click the Download link a second time. It says *already used*.

---

## Everyday admin (all in the Sheet)
| You want to… | Do this in the row |
|---|---|
| Move someone to a new computer | Clear **Machine ID** and **Computer** |
| Let someone download again | Clear **Download used** and **Link expires** |
| Block a code (refund, abuse) | Set **Status** to `disabled` |
| Give a free copy | In Code.gs, edit `giveCopy` with their email → **Run ▶** |

## Notes
- **When you change Code.gs later:** use **Deploy → Manage deployments → Edit → New version**. This keeps the same URL, so the app and the webhook keep working.
- **How downloads stay private:** a download is a temporary copy of your installer. It is deleted about 20 minutes later, so a copied link stops working. Your original files are never shared.
- **Email limit:** Gmail lets Apps Script send about 100 emails a day on a free account (1,500 on Google Workspace).
- **Unlocks are tied to the computer:** copying the app's unlock file to another computer does not work.
