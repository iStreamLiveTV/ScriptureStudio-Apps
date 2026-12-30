/**
 * Scripture Studio — "Buy me a coffee" unlock server
 * Made by David M · iStream Live (istreamlive.net)
 *
 * Runs free inside your own Google account (Google Apps Script). It:
 *   1. hears every new coffee from Buy Me a Coffee (webhook),
 *   2. emails the supporter a ONE-TIME download link + an unlock code,
 *   3. serves the installer as a temporary copy that is deleted after a few minutes,
 *   4. unlocks the app on ONE computer only (the first one that uses the code).
 * Everything is kept in a Google Sheet that you can open any time.
 * Setup: see SETUP.md (copy, paste, click — no Terminal).
 */

// ─────────────────────────── your settings ───────────────────────────
const CONFIG = {
  PRODUCT: 'Scripture Studio',
  // Secret word for the Buy Me a Coffee webhook (already made for you — run showLinks to get the full webhook link).
  WEBHOOK_KEY: 'PUT_YOUR_SECRET_ADMIN_WORD_HERE',
  MIN_AMOUNT: 10,                      // smallest support (in dollars) that unlocks the download
  PRICES: '$10, $25 or $40',           // shown on your share page
  // Installers: nothing to fill in. Just upload the .dmg and the .exe into the Drive folder
  // "Scripture Studio installers (private)" that setup makes. The newest of each is used.
  FILES: { mac: '', win: '' },
  LINK_MINUTES: 20,                    // the temporary download copy is deleted after this many minutes
  SUPPORT_PHONE: '619-358-5862',
  SUPPORT_SITE: 'https://istreamlive.net',
  COFFEE_PAGE: 'https://buymeacoffee.com/istreamlive',
  // No webhook page? Paste your Buy Me a Coffee API token here (developers.buymeacoffee.com → Create token).
  // The script then checks for new coffees by itself every 5 minutes.
  BMC_TOKEN: 'PASTE_YOUR_TOKEN_HERE',
  OWNER_EMAIL: 'me',                   // 'me' = your Google account email gets a note for every coffee and unlock ('' = off)
  // Newest app versions. Change these after you upload new installers to the Drive folder —
  // every installed app then shows "Update ready" and downloads it in one click.
  LATEST_FREE: '1.1.0',
  LATEST_PRO: '1.1.0',
  UPDATE_NOTES: 'New: Videos — play MP4, MOV and GIF on the projector and the stream, loop them or make a playlist.',
};
// ──────────────────────────────────────────────────────────────────────

const COLS = ['Date', 'Email', 'Name', 'Amount', 'Unlock code', 'Download used', 'Downloaded at', 'Download link', 'Link expires',
              'Computer', 'Machine ID', 'Activated at', 'Status', 'Coffee ID', 'Token', 'Note'];
const C = Object.fromEntries(COLS.map((c, i) => [c, i + 1]));

/** Run this once from the editor (Run ▶ setup). Makes the Sheet, the temp folder and the clean-up timer. */
function setup() {
  const p = PropertiesService.getScriptProperties();
  if (!p.getProperty('SHEET_ID')) {
    const ss = SpreadsheetApp.create(CONFIG.PRODUCT + ' — coffee unlocks');
    const sh = ss.getSheets()[0]; sh.setName('Unlocks');
    sh.getRange(1, 1, 1, COLS.length).setValues([COLS]).setFontWeight('bold').setBackground('#1f2430').setFontColor('#ffffff');
    sh.setFrozenRows(1);
    p.setProperty('SHEET_ID', ss.getId());
  }
  if (!p.getProperty('INSTALLERS')) p.setProperty('INSTALLERS', DriveApp.createFolder(CONFIG.PRODUCT + ' installers (private)').getId());
  if (!p.getProperty('TEMP_FOLDER')) p.setProperty('TEMP_FOLDER', DriveApp.createFolder(CONFIG.PRODUCT + ' downloads (temporary — do not share)').getId());
  ScriptApp.getProjectTriggers().filter(t => t.getHandlerFunction() === 'cleanup').forEach(t => ScriptApp.deleteTrigger(t));
  ScriptApp.newTrigger('cleanup').timeBased().everyMinutes(10).create();
  ScriptApp.getProjectTriggers().filter(t => t.getHandlerFunction() === 'checkCoffees').forEach(t => ScriptApp.deleteTrigger(t));
  if (hasToken_()) { checkCoffees(true); ScriptApp.newTrigger('checkCoffees').timeBased().everyMinutes(5).create(); Logger.log('✓ Checking Buy Me a Coffee every 5 minutes.'); }
  Logger.log('✓ Setup done.');
  Logger.log('Your Sheet: ' + SpreadsheetApp.openById(p.getProperty('SHEET_ID')).getUrl());
  Logger.log('Upload your .dmg and Setup.exe here: ' + DriveApp.getFolderById(p.getProperty('INSTALLERS')).getUrl());
  Logger.log('Next: Deploy → New deployment → Web app (Me / Anyone), then run showLinks.');
}

/** After you Deploy, run this: it prints the two links you need. */
function showLinks() {
  const u = ScriptApp.getService().getUrl();
  if (!u) { Logger.log('Deploy first: Deploy → New deployment → Web app (Execute as Me, access Anyone).'); return; }
  Logger.log('① For the app (src/config.js → serverUrl):\n' + u);
  Logger.log('② For Buy Me a Coffee → Webhooks → URL:\n' + u + '?k=' + CONFIG.WEBHOOK_KEY);
}

function installer_(which) {
  if (CONFIG.FILES[which]) return DriveApp.getFileById(CONFIG.FILES[which]);
  const id = PropertiesService.getScriptProperties().getProperty('INSTALLERS'); if (!id) return null;
  const it = DriveApp.getFolderById(id).getFiles(); let best = null;
  while (it.hasNext()) {
    const f = it.next(), n = f.getName().toLowerCase();
    const ok = which === 'win' ? /\.exe$/.test(n) : /\.(dmg|pkg|zip)$/.test(n);
    if (ok && !f.isTrashed() && (!best || f.getLastUpdated() > best.getLastUpdated())) best = f;
  }
  return best;
}
function ownerEmail_() { return CONFIG.OWNER_EMAIL === 'me' ? Session.getEffectiveUser().getEmail() : CONFIG.OWNER_EMAIL; }

function sheet_() { return SpreadsheetApp.openById(PropertiesService.getScriptProperties().getProperty('SHEET_ID')).getSheetByName('Unlocks'); }
function rows_() { const sh = sheet_(); const n = sh.getLastRow() - 1; return n > 0 ? sh.getRange(2, 1, n, COLS.length).getValues() : []; }
function findRow_(col, value) { const v = String(value || '').trim(); if (!v) return null; const r = rows_(); for (let i = 0; i < r.length; i++) if (String(r[i][C[col] - 1]).trim() === v) return { n: i + 2, v: r[i] }; return null; }
function set_(n, col, value) { sheet_().getRange(n, C[col]).setValue(value); }
function url_() { return ScriptApp.getService().getUrl(); }
function rand_(len, abc) { abc = abc || 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; let s = ''; const b = Utilities.getUuid().replace(/-/g, '') + Utilities.getUuid().replace(/-/g, ''); for (let i = 0; i < len; i++) s += abc[parseInt(b.substr(i * 2 % 60, 2), 16) % abc.length]; return s; }
function newCode_() { let c; do { c = 'SS-' + rand_(4) + '-' + rand_(4) + '-' + rand_(4); } while (findRow_('Unlock code', c)); return c; }
function json_(o) { return ContentService.createTextOutput(JSON.stringify(o)).setMimeType(ContentService.MimeType.JSON); }
function find_(o, names) {           // first name (in order of preference) found anywhere in the webhook body
  for (const n of names) { const v = deep_(o, n); if (v !== '') return v; }
  return '';
}
function deep_(o, n) {
  if (!o || typeof o !== 'object') return '';
  if (o[n] !== undefined && o[n] !== null && typeof o[n] !== 'object') return o[n];
  for (const k of Object.keys(o)) { const v = deep_(o[k], n); if (v !== '') return v; }
  return '';
}

// ─────────────── 1) Buy Me a Coffee → webhook ───────────────
function doPost(e) {
  if (!e || !e.parameter || e.parameter.k !== CONFIG.WEBHOOK_KEY) return json_({ ok: false, error: 'not allowed' });
  let body = {};
  try { body = JSON.parse(e.postData.contents || '{}'); } catch (err) { return json_({ ok: false, error: 'bad json' }); }
  const type = String(body.type || body.event || body.event_type || '').toLowerCase();
  const email = String(find_(body, ['supporter_email', 'payer_email', 'email'])).trim().toLowerCase();
  const name = String(find_(body, ['supporter_name', 'payer_name', 'name']) || '');
  const amount = Number(find_(body, ['amount', 'total_amount', 'support_coffee_price', 'price']) || 0);
  const id = String(find_(body, ['support_id', 'transaction_id', 'purchase_id', 'id']) || Utilities.getUuid());
  const lock = LockService.getScriptLock(); lock.waitLock(20000);
  try {
    if (/refund/.test(type)) { const r = findRow_('Coffee ID', id) || findRow_('Email', email); if (r) set_(r.n, 'Status', 'refunded'); return json_({ ok: true, refunded: !!r }); }
    if (/(cancel|delete|wishlist|commission|membership\.(updated|cancelled))/.test(type)) return json_({ ok: true, ignored: type });
    if (!email) return json_({ ok: true, ignored: 'no email' });
    if (findRow_('Coffee ID', id)) return json_({ ok: true, duplicate: true });
    if (amount && amount < CONFIG.MIN_AMOUNT) { notifyOwner_('Small coffee (not unlocked)', email + ' — $' + amount); return json_({ ok: true, ignored: 'below minimum' }); }
    issue_(email, name, amount, id, '');
    return json_({ ok: true });
  } finally { lock.releaseLock(); }
}

/** Make a code + one-time link for someone and email it. Also handy by hand: run giveCopy() for a friend or a test. */
function issue_(email, name, amount, coffeeId, note, noEmail) {
  const code = newCode_(), token = rand_(28, 'abcdefghijkmnpqrstuvwxyz23456789');
  sheet_().appendRow([new Date(), email, name, amount, code, '', '', '', '', '', '', '', 'active', coffeeId, token, note || '']);
  const dl = url_() + '?d=' + token, act = url_() + '?a=' + code;
  const html = `<div style="font-family:Arial,sans-serif;max-width:560px;color:#111">
    <h2 style="margin:0 0 6px">Thank you for the coffee! ☕</h2>
    <p>${name ? 'Hi ' + escape_(name) + ', y' : 'Y'}our copy of <b>${CONFIG.PRODUCT}</b> is ready.</p>
    <p style="margin:22px 0"><a href="${dl}" style="background:#7c5cff;color:#fff;padding:14px 22px;border-radius:10px;text-decoration:none;font-weight:bold;font-size:16px">⬇ Download ${CONFIG.PRODUCT}</a></p>
    <p style="font-size:13px;color:#555">This link works <b>one time</b>. It is just for you — please don't forward it.</p>
    <p><b>After installing</b>, unlock it on your computer with one click:<br>
      <a href="${act}">Activate ${CONFIG.PRODUCT}</a> &nbsp;—&nbsp; or type this unlock code in the app: <b style="font-family:monospace;font-size:16px">${code}</b></p>
    <p style="font-size:13px;color:#555">One code works on one computer. New computer? Text ${CONFIG.SUPPORT_PHONE} and we'll move it.</p>
    <p style="font-size:13px;color:#555">— David M · iStream Live · <a href="${CONFIG.SUPPORT_SITE}">${CONFIG.SUPPORT_SITE.replace(/^https?:\/\//, '')}</a></p></div>`;
  if (noEmail) return code;
  MailApp.sendEmail({ to: email, subject: `Your ${CONFIG.PRODUCT} download (one-time link)`, htmlBody: html, name: 'iStream Live', body: `Thank you for the coffee!\nDownload (one time): ${dl}\nUnlock code: ${code}\nActivate: ${act}` });
  notifyOwner_('☕ New coffee — ' + CONFIG.PRODUCT, `${name} <${email}> · $${amount} · ${code}`);
  return code;
}
/** Give a free copy by hand: put their email here and press Run ▶ giveCopy */
function giveCopy() { issue_('someone@example.com', 'Friend', 0, 'manual-' + Date.now(), 'given by hand'); }

// ─────────────── 1b) no webhook needed: check Buy Me a Coffee every 5 minutes ───────────────
function hasToken_() { return CONFIG.BMC_TOKEN && !/PASTE_/.test(CONFIG.BMC_TOKEN); }
function bmc_(path) {
  const res = UrlFetchApp.fetch('https://developers.buymeacoffee.com/api/v1/' + path, { headers: { Authorization: 'Bearer ' + CONFIG.BMC_TOKEN }, muteHttpExceptions: true });
  if (res.getResponseCode() !== 200) { Logger.log('Buy Me a Coffee said ' + res.getResponseCode() + ' for ' + path + ': ' + res.getContentText().slice(0, 200)); return []; }
  const j = JSON.parse(res.getContentText() || '{}');
  return Array.isArray(j.data) ? j.data : (Array.isArray(j) ? j : []);
}
/** Runs every 5 minutes. The first run only remembers the coffees you already had (no emails for old ones). */
function checkCoffees(firstRun) {
  if (!hasToken_()) return;
  const p = PropertiesService.getScriptProperties();
  const seen = JSON.parse(p.getProperty('SEEN') || '[]'), had = p.getProperty('SEEN') !== null;
  const items = [];
  bmc_('supporters').forEach(x => items.push({ id: 'bmc-' + find_(x, ['support_id', 'id']), x,
    amount: Number(find_(x, ['support_coffee_price']) || 0) * Number(find_(x, ['support_coffees']) || 1) || Number(find_(x, ['amount']) || 0),
    refunded: String(find_(x, ['is_refunded', 'refunded']) || '') === 'true' || find_(x, ['is_refunded']) === 1 }));
  bmc_('extras').forEach(x => items.push({ id: 'bmcx-' + find_(x, ['purchase_id', 'id']), x,
    amount: Number(find_(x, ['purchase_amount', 'amount', 'price']) || 0), refunded: String(find_(x, ['purchase_is_revoked', 'is_revoked']) || '') === '1' }));
  const lock = LockService.getScriptLock(); lock.waitLock(20000);
  try {
    for (const it of items) {
      if (seen.indexOf(it.id) >= 0) continue;
      seen.push(it.id);
      if (firstRun === true || !had || it.refunded) continue;            // old coffees: just remember them
      const email = String(find_(it.x, ['payer_email', 'supporter_email', 'email'])).trim().toLowerCase();
      const name = String(find_(it.x, ['supporter_name', 'payer_name', 'name']) || '');
      if (!email || findRow_('Coffee ID', it.id)) continue;
      if (it.amount && it.amount < CONFIG.MIN_AMOUNT) { notifyOwner_('Small coffee (not unlocked)', email + ' — $' + it.amount); continue; }
      issue_(email, name, it.amount, it.id, '');
    }
  } finally { lock.releaseLock(); }
  p.setProperty('SEEN', JSON.stringify(seen.slice(-800)));
}

// ─────────────── 1d) admin API for Keys-Admin.html (your own page on your computer) ───────────────
function adminApi_(q) {
  if (q.k !== CONFIG.WEBHOOK_KEY) return json_({ ok: false, error: 'Wrong admin password.' });
  const lock = LockService.getScriptLock(); lock.waitLock(20000);
  try {
    const act = String(q.act || 'list'), code = String(q.code || '').trim().toUpperCase();
    const row = () => findRow_('Unlock code', code);
    let msg = '';
    if (act === 'free') { const c = issue_(String(q.email || '').trim().toLowerCase() || ('free-' + Date.now() + '@key'), String(q.name || 'Free key'), 0, 'free-' + Date.now(), 'free key', true); msg = 'Free key: ' + c; }
    else if (act === 'send') { const em = String(q.email || '').trim().toLowerCase(); if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(em)) return json_({ ok: false, error: 'That email does not look right.' }); msg = 'Sent to ' + em + ' — code ' + issue_(em, String(q.name || ''), 0, 'hand-' + Date.now(), 'sent by hand'); }
    else if (act === 'updateall') {
      let sent = 0, skipped = 0;
      rows_().forEach((v, i) => {
        const em = String(v[C['Email'] - 1] || ''), st = String(v[C['Status'] - 1]);
        if (st !== 'active' || !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(em) || /@key$/.test(em)) { skipped++; return; }
        try { sendUpdate_(em, v[C['Name'] - 1], v[C['Unlock code'] - 1], i + 2); sent++; } catch (e) { skipped++; }
      });
      msg = 'Update email sent to ' + sent + ' people' + (skipped ? ' (' + skipped + ' skipped: free keys, disabled or no email)' : '') + '.';
    }
    else if (act === 'resetall') { const sh = sheet_(), n = sh.getLastRow() - 1; if (n > 0) { sh.getRange(2, C['Computer'], n, 1).clearContent(); sh.getRange(2, C['Machine ID'], n, 1).clearContent(); sh.getRange(2, C['Activated at'], n, 1).clearContent(); } msg = 'All ' + Math.max(n, 0) + ' keys reset — each can be activated again on one computer.'; }
    else if (act !== 'list') {
      const r = row(); if (!r) return json_({ ok: false, error: 'Code not found.' });
      if (act === 'reset') { set_(r.n, 'Machine ID', ''); set_(r.n, 'Computer', ''); set_(r.n, 'Activated at', ''); msg = code + ' reset.'; }
      else if (act === 'redl') { ['Download used', 'Downloaded at', 'Download link', 'Link expires'].forEach(c => set_(r.n, c, '')); msg = code + ' can download once more.'; }
      else if (act === 'disable') { set_(r.n, 'Status', 'disabled'); msg = code + ' disabled.'; }
      else if (act === 'enable') { set_(r.n, 'Status', 'active'); msg = code + ' active again.'; }
      else if (act === 'resend') { set_(r.n, 'Status', 'disabled'); const em = r.v[C['Email'] - 1]; msg = 'New code ' + issue_(em, r.v[C['Name'] - 1], r.v[C['Amount'] - 1], 'resend-' + Date.now(), 'replaces ' + code) + ' sent to ' + em + '.'; }
    }
    const keys = rows_().map(v => ({ date: v[C['Date'] - 1] ? new Date(v[C['Date'] - 1]).toISOString() : '', email: v[C['Email'] - 1], name: v[C['Name'] - 1], amount: v[C['Amount'] - 1], code: v[C['Unlock code'] - 1],
      download: v[C['Download used'] - 1] || '', computer: v[C['Computer'] - 1] || '', status: v[C['Status'] - 1] })).reverse();
    return json_({ ok: true, msg, keys });
  } finally { lock.releaseLock(); }
}

/** Called by the Keys-Admin page. */
// A fresh one-time download link for a code that is already active (used by updates).
function freshLink_(n) {
  const token = rand_(28, 'abcdefghijkmnpqrstuvwxyz23456789');
  set_(n, 'Token', token); ['Download used', 'Downloaded at', 'Download link', 'Link expires'].forEach(c => set_(n, c, ''));
  return token;
}
// The app's "Download update" button opens ?u=CODE → straight to a new one-time download.
function update_(q) {
  const code = String(q.u || '').trim().toUpperCase();
  let token = '';
  if (/^SS-[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$/.test(code)) {
    const lock = LockService.getScriptLock(); lock.waitLock(20000);
    try { const r = findRow_('Unlock code', code); if (r && String(r.v[C['Status'] - 1]) === 'active') token = freshLink_(r.n); }
    finally { lock.releaseLock(); }
  }
  if (!token) {
    const t = HtmlService.createTemplateFromFile('Landing'); t.cfg = CONFIG;
    return t.evaluate().setTitle('Update ' + CONFIG.PRODUCT).addMetaTag('viewport', 'width=device-width, initial-scale=1');
  }
  const t = HtmlService.createTemplateFromFile('Download'); t.token = token; t.code = ''; t.mode = 'download'; t.cfg = CONFIG; return page_(t);
}
function sendUpdate_(email, name, code, n) {
  const dl = url_() + '?d=' + freshLink_(n);
  MailApp.sendEmail({ to: email, name: 'iStream Live', subject: `${CONFIG.PRODUCT} ${CONFIG.LATEST_FREE} is ready — update`,
    htmlBody: `<div style="font-family:Arial,sans-serif;max-width:560px;color:#111"><h2 style="margin:0 0 6px">${CONFIG.PRODUCT} ${CONFIG.LATEST_FREE} is ready</h2>
    <p>${escape_(CONFIG.UPDATE_NOTES)}</p>
    <p style="margin:22px 0"><a href="${dl}" style="background:#7c5cff;color:#fff;padding:14px 22px;border-radius:10px;text-decoration:none;font-weight:bold;font-size:16px">⬇ Download the update</a></p>
    <p style="font-size:13px;color:#555">Install it over the old one — your songs, pictures, settings and unlock code (<b>${code}</b>) stay. This link works one time.</p>
    <p style="font-size:13px;color:#555">— David M · iStream Live</p></div>`,
    body: `${CONFIG.PRODUCT} ${CONFIG.LATEST_FREE} is ready.\n${CONFIG.UPDATE_NOTES}\nDownload (one time): ${dl}\nYour unlock code stays: ${code}` });
}
function adminRun(p) { return JSON.parse(adminApi_(p || {}).getContent()); }

// ─────────────── 2) pages + 3) the app's unlock check ───────────────
function doGet(e) {
  const q = (e && e.parameter) || {};
  if (q.api === 'version') return json_({ ok: true, free: CONFIG.LATEST_FREE, pro: CONFIG.LATEST_PRO, version: CONFIG.LATEST_FREE, notes: CONFIG.UPDATE_NOTES });
  if (q.api === 'admin') return adminApi_(q);
  if (q.u !== undefined) return update_(q);
  if (q.api) return api_(q);
  if (q.admin !== undefined) {                                   // your private keys page:  YOUR_LINK?admin
    const t = HtmlService.createTemplateFromFile('Keys-Admin'); t.key = q.admin === CONFIG.WEBHOOK_KEY ? q.admin : '';
    return t.evaluate().setTitle(CONFIG.PRODUCT + ' — Keys Admin').addMetaTag('viewport', 'width=device-width, initial-scale=1');
  }
  if (q.d) { const t = HtmlService.createTemplateFromFile('Download'); t.token = q.d; t.code = ''; t.mode = 'download'; t.cfg = CONFIG; return page_(t); }
  if (q.a) { const t = HtmlService.createTemplateFromFile('Download'); t.token = ''; t.code = q.a; t.mode = 'activate'; t.cfg = CONFIG; return page_(t); }
  const t = HtmlService.createTemplateFromFile('Landing'); t.cfg = CONFIG;     // the page you share: "Get Scripture Studio"
  return t.evaluate().setTitle('Get ' + CONFIG.PRODUCT + ' — buy me a coffee').addMetaTag('viewport', 'width=device-width, initial-scale=1')
    .setXFrameOptionsMode(HtmlService.XFrameOptionsMode.ALLOWALL);   // lets istreamlive.net show this page without Google's banner
}
function page_(t) { return t.evaluate().setTitle(CONFIG.PRODUCT + ' — download').addMetaTag('viewport', 'width=device-width, initial-scale=1').setXFrameOptionsMode(HtmlService.XFrameOptionsMode.DEFAULT); }

/** Called by the download page when the button is pressed. Uses up the link. */
function claim(token, which) {
  const lock = LockService.getScriptLock(); lock.waitLock(20000);
  try {
    const r = findRow_('Token', token);
    if (!r) return { ok: false, reason: 'This download link is not valid.' };
    const v = r.v, status = String(v[C['Status'] - 1]);
    if (status !== 'active') return { ok: false, reason: 'This download is no longer available (' + status + '). Text ' + CONFIG.SUPPORT_PHONE + '.' };
    const used = v[C['Download used'] - 1], exp = v[C['Link expires'] - 1];
    if (used) {
      // the same person can retry for a few minutes (e.g. the download stopped); after that the link is dead
      if (exp && new Date(exp).getTime() > Date.now() && v[C['Download link'] - 1]) return { ok: true, url: v[C['Download link'] - 1], code: v[C['Unlock code'] - 1], again: true };
      return { ok: false, reason: 'This one-time link was already used. Need it again? Text ' + CONFIG.SUPPORT_PHONE + '.' };
    }
    const src = installer_(which === 'win' ? 'win' : 'mac');
    if (!src) return { ok: false, reason: 'The installer is not uploaded yet. Please text ' + CONFIG.SUPPORT_PHONE + '.' };
    const folder = DriveApp.getFolderById(PropertiesService.getScriptProperties().getProperty('TEMP_FOLDER'));
    const copy = src.makeCopy(src.getName(), folder);
    copy.setSharing(DriveApp.Access.ANYONE_WITH_LINK, DriveApp.Permission.VIEW);
    const url = 'https://drive.usercontent.google.com/download?id=' + copy.getId() + '&export=download&confirm=t';
    const until = new Date(Date.now() + CONFIG.LINK_MINUTES * 60000);
    set_(r.n, 'Download used', which === 'win' ? 'Windows' : 'Mac'); set_(r.n, 'Downloaded at', new Date());
    set_(r.n, 'Download link', url); set_(r.n, 'Link expires', until);
    const list = JSON.parse(PropertiesService.getScriptProperties().getProperty('TEMP') || '[]');
    list.push({ id: copy.getId(), until: until.getTime() });
    PropertiesService.getScriptProperties().setProperty('TEMP', JSON.stringify(list));
    return { ok: true, url, code: v[C['Unlock code'] - 1] };
  } finally { lock.releaseLock(); }
}

/** Every 10 minutes: delete the temporary copies so old links stop working. */
function cleanup() {
  const p = PropertiesService.getScriptProperties();
  const list = JSON.parse(p.getProperty('TEMP') || '[]'), keep = [];
  for (const f of list) {
    if (f.until > Date.now()) { keep.push(f); continue; }
    try { DriveApp.getFileById(f.id).setTrashed(true); } catch (err) { /* already gone */ }
  }
  p.setProperty('TEMP', JSON.stringify(keep));
}

function api_(q) {
  const code = String(q.code || '').trim().toUpperCase(), machine = String(q.machine || '').trim();
  if (!/^SS-[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$/.test(code) || !machine) return json_({ ok: false, reason: 'Please use the unlock code from your email.' });
  const lock = LockService.getScriptLock(); lock.waitLock(20000);
  try {
    const r = findRow_('Unlock code', code);
    if (!r) return json_({ ok: false, reason: 'That unlock code was not found. Check your email, or text ' + CONFIG.SUPPORT_PHONE + '.' });
    const v = r.v, status = String(v[C['Status'] - 1]), bound = String(v[C['Machine ID'] - 1] || '');
    if (status !== 'active') return json_({ ok: false, revoked: true, reason: 'This unlock code is no longer active (' + status + ').' });
    if (bound && bound !== machine) return json_({ ok: false, blocked: true, reason: 'This unlock code is already used on another computer. One code works on one computer. New computer? Text ' + CONFIG.SUPPORT_PHONE + ' and we\'ll move it.' });
    if (q.api === 'check') return json_({ ok: !!bound, email: v[C['Email'] - 1], reason: bound ? '' : 'Please unlock again.' });
    if (!bound) {
      set_(r.n, 'Machine ID', machine); set_(r.n, 'Computer', String(q.computer || '') + ' · ' + String(q.os || '')); set_(r.n, 'Activated at', new Date());
      notifyOwner_('🔓 Unlocked — ' + CONFIG.PRODUCT, `${v[C['Email'] - 1]} · ${q.computer || ''} (${q.os || ''})`);
    }
    return json_({ ok: true, email: v[C['Email'] - 1] });
  } finally { lock.releaseLock(); }
}

function notifyOwner_(subject, text) { const to = ownerEmail_(); if (to) try { MailApp.sendEmail(to, subject, text); } catch (err) { /* quota */ } }
function escape_(s) { return String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c])); }

/** Test without spending money: press Run ▶ testCoffee — the real email goes to YOUR Google account. */
function testCoffee() {
  const fake = { type: 'donation.created', data: { supporter_email: Session.getEffectiveUser().getEmail(), supporter_name: 'Test', amount: 10, support_id: 'test-' + Date.now() } };
  const res = doPost({ parameter: { k: CONFIG.WEBHOOK_KEY }, postData: { contents: JSON.stringify(fake) } });
  Logger.log(res.getContent());
}
