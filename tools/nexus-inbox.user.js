// ==UserScript==
// @name         Nexus Mod Inbox
// @namespace    wisedragoon
// @version      0.8.0
// @description  One dashboard for the posts and bug reports on all my Dune: Awakening mods, with replies
// @match        https://www.nexusmods.com/*
// @run-at       document-idle
// @grant        none
// ==/UserScript==

// Nexus has no API for mod comments or bug reports, and Cloudflare blocks anything but a real browser, so this
// runs in the logged-in browser and calls the same server-rendered fragments the site's own tabs load.
// It reads when you open the inbox, press Refresh, and every 5 minutes in whichever Nexus tab is open (in the
// background too), one request at a time. It only posts when you press Send. New messages show as a number in the
// tab title and, once the bell in the header is on, as a desktop notification.
(() => {
  'use strict';
  if (window.top !== window) return;

  const VERSION = '0.8.0'; // keep in step with @version: shown in the header so a stale copy is easy to spot
  const GAME = 'duneawakening', GAME_ID = 7828;
  // Only the list a fresh install starts with. The list in use is a setting (the gear next to "Mods" in the inbox),
  // kept in this browser, so adding a mod does not need a new version of this script.
  const DEFAULT_MODS = [[109, 'WiseCore'], [110, 'Storage Sorter'], [111, 'Better Building'], [112, 'Elevator'],
    [113, 'More Plots'], [114, 'Placement Snap'], [115, 'ATM'], [116, 'Blood Tanks'], [117, 'Damage Numbers'], [126, 'Game Tweaks'], [132, 'Portals']];
  const STATUSES = [[0, 'New issue'], [2, 'Being looked at'], [7, 'Needs more info'], [1, 'Known issue'],
    [3, 'Fixed'], [4, 'Duplicate'], [5, 'Not a bug'], [6, "Won't fix"]];
  const FINAL = new Set([3, 4, 5, 6]);
  const AUTO_MS = 5 * 60e3, ERROR_PAUSE_MS = 30 * 60e3, THREAD_RECHECK_MS = 15 * 60e3, GAP_MS = 350, MAX_LEN = 5000, KEY = 'wd-mod-inbox-v1';

  // ---------- state ----------
  const stored = () => { try { return JSON.parse(localStorage.getItem(KEY)) || {}; } catch { return {}; } };
  const state = Object.assign({ modList: DEFAULT_MODS.map(m => [...m]), mods: {}, ack: {}, done: {}, pins: {}, notify: false, notified: null, lastRefresh: 0, lock: 0, pauseUntil: 0, me: null }, stored());
  if (!Array.isArray(state.modList) || !state.modList.every(m => Array.isArray(m) && Number.isInteger(m[0]) && typeof m[1] === 'string')) state.modList = DEFAULT_MODS.map(m => [...m]);
  if (state.baselined) { for (const m of Object.values(state.mods)) m.baselined = true; delete state.baselined; } // was one global flag
  const save = () => { try { localStorage.setItem(KEY, JSON.stringify(state)); } catch { /* quota: next refresh rebuilds */ } };
  const ui = { open: false, manage: false, sideSig: null, mod: 'all', view: 'needs', q: '', sel: null, busy: false, progress: '', errors: [], drafts: {}, sending: false, sendErr: '', note: '', edit: null, preview: false, draftH: 0 };
  const me = () => String(window.USER_ID || state.me || '');

  // ---------- helpers ----------
  // The pause between two requests. A tab in the background has its timers held back (to one wake-up a minute after
  // 5 minutes), which would stretch the ~30 pauses of one refresh to half an hour: there the requests just follow
  // each other, one at a time.
  const sleep = ms => document.hidden ? Promise.resolve() : new Promise(r => setTimeout(r, ms));
  const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const dom = html => new DOMParser().parseFromString(html, 'text/html');
  const plain = html => dom(String(html).replace(/<br\s*\/?>/gi, ' ')).body.textContent.replace(/\s+/g, ' ').trim();
  const ago = s => {
    const d = Date.now() / 1e3 - s;
    if (d < 60) return 'just now';
    if (d < 3600) return Math.floor(d / 60) + 'm ago';
    if (d < 86400) return Math.floor(d / 3600) + 'h ago';
    if (d < 7 * 86400) return Math.floor(d / 86400) + 'd ago';
    return new Date(s * 1e3).toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' });
  };
  const full = s => new Date(s * 1e3).toLocaleString();
  const modUrl = id => `https://www.nexusmods.com/${GAME}/mods/${id}`;
  const listed = id => state.modList.some(m => m[0] === +id);
  const modName = id => (state.modList.find(m => m[0] === +id) || [0, '#' + id])[1];
  const nameHue = n => [...String(n)].reduce((h, c) => (h * 31 + c.charCodeAt(0)) % 360, 7);
  const modHue = id => (state.modList.findIndex(m => m[0] === +id) * 137.5 + 20) % 360; // golden angle: neighbours stay distinct
  const statusCode = t => Number.isInteger(t.statusCode) ? t.statusCode : (STATUSES.find(s => s[1].toLowerCase() === String(t.status).toLowerCase()) || [])[0];

  // Comment HTML comes from other people and is mounted on nexusmods.com with the owner's session:
  // rebuild it from an allowlist instead of trusting it.
  const KEEP = new Set(['A', 'B', 'STRONG', 'I', 'EM', 'U', 'S', 'STRIKE', 'DEL', 'CODE', 'PRE', 'BLOCKQUOTE', 'UL', 'OL', 'LI',
    'BR', 'IMG', 'P', 'DIV', 'SPAN', 'H1', 'H2', 'H3', 'H4', 'H5', 'H6', 'HR', 'TABLE', 'TBODY', 'THEAD', 'TR', 'TD', 'TH']);
  const DROP = new Set(['SCRIPT', 'STYLE', 'IFRAME', 'OBJECT', 'EMBED', 'FORM', 'INPUT', 'BUTTON', 'TEXTAREA', 'SELECT', 'LINK',
    'META', 'SVG', 'VIDEO', 'AUDIO', 'TEMPLATE', 'NOSCRIPT']);
  function sanitize(src) {
    const out = dom('');
    const walk = (from, to) => {
      for (const n of from.childNodes) {
        if (n.nodeType === 3) { to.appendChild(out.createTextNode(n.nodeValue)); continue; }
        if (n.nodeType !== 1) continue;
        const T = n.tagName.toUpperCase();
        if (DROP.has(T)) continue;
        if (!KEEP.has(T)) { walk(n, to); continue; }
        const e = out.createElement(T.toLowerCase());
        if (T === 'A') {
          const h = n.getAttribute('href') || '';
          if (/^(https?:|\/|#)/i.test(h)) { e.setAttribute('href', new URL(h, location.origin).href); e.setAttribute('target', '_blank'); e.setAttribute('rel', 'noopener noreferrer'); }
        }
        if (T === 'IMG') {
          const s = n.getAttribute('src') || '';
          if (!/^https:/i.test(s)) continue;
          e.setAttribute('src', s); e.setAttribute('loading', 'lazy'); e.setAttribute('referrerpolicy', 'no-referrer');
          if (n.getAttribute('alt')) e.setAttribute('alt', n.getAttribute('alt'));
        }
        walk(n, e); to.appendChild(e);
      }
    };
    walk(src, out.body);
    return out.body.innerHTML;
  }

  // ---------- talking to Nexus ----------
  async function nx(url, body, method = 'POST') {
    const o = { credentials: 'same-origin', headers: { 'X-Requested-With': 'XMLHttpRequest' } };
    if (body != null) { o.method = method; o.headers['Content-Type'] = 'application/x-www-form-urlencoded; charset=UTF-8'; o.body = body; }
    const r = await fetch(url, o), t = await r.text();
    if (r.status === 403 && /Just a moment/i.test(t)) throw Object.assign(new Error('Cloudflare check'), { cloudflare: true });
    if (!r.ok) {
      let why = ''; try { why = plain(JSON.parse(t).message || ''); } catch { /* not JSON */ }
      throw new Error('HTTP ' + r.status + (why ? ': ' + why.slice(0, 160) : ''));
    }
    return t;
  }
  const form = o => new URLSearchParams(o).toString();
  const FRAG = '/Core/Libs/Common/Widgets/';
  const postsUrl = (id, thread) => `${FRAG}CommentContainer?tabbed=1&object_id=${id}&game_id=${GAME_ID}&object_type=1&thread_id=${thread}&skip_opening_post=0&user_is_blocked=&searchable=true`;
  const bugsUrl = id => `${FRAG}ModBugsTab?id=${id}&game_id=${GAME_ID}`;
  const repliesReq = issue => nx(FRAG + 'ModBugReplyList', form({ issue_id: issue }));

  // ---------- parsing ----------
  const avatarOf = li => { const s = li.querySelector('.comment-user img')?.getAttribute('src') || ''; return /^https:/i.test(s) ? s : ''; };
  const uidOf = s => (String(s || '').match(/avatars\.nexusmods\.com\/(\d+)|\/users\/(\d+)/) || []).slice(1).find(Boolean) || '';

  function parseThreadId(html) {
    const a = dom(html).querySelector('#mod-page-tab-posts a[data-target]');
    return a ? new URL(a.dataset.target, location.origin).searchParams.get('thread_id') : null;
  }

  // The site puts an edit form in the page for every comment you may edit; its text is the BBCode source.
  // Tokens go in a side map (edit) and are never stored; the message keeps only the source (raw).
  const sourceOf = ta => ta.value.replace(/\u00a0/g, ' ');

  function parsePosts(html, modId) {
    const d = dom(html), edit = {};
    const msg = li => {
      const avatar = avatarOf(li);
      const uid = uidOf(avatar) || uidOf(li.querySelector('.comment-name a')?.getAttribute('href'));
      const isAuthor = li.classList.contains('comment-author');
      if (isAuthor && uid && !window.USER_ID) state.me = uid;
      const text = li.querySelector('.comment-content-text');
      const html2 = text ? sanitize(text) : '';
      const cid = li.id.replace('comment-', '');
      const m = {
        id: 'p' + cid, user: li.querySelector('.comment-name')?.textContent.trim() || '?',
        avatar, mine: isAuthor || (!!uid && uid === me()),
        time: +li.querySelector('.comment-content time')?.getAttribute('data-date') || 0, html: html2, txt: plain(html2),
      };
      // by exact id: a top-level comment without a form of its own must not pick up a reply's form
      const ta = m.mine && li.querySelector('#edit-comment-post-' + cid), tok = li.querySelector('#submit-edit-comment-' + cid)?.getAttribute('data-csrf-token');
      if (ta && tok) { m.raw = sourceOf(ta); m.emo = li.querySelector('#edit-comment-use-emoticons-' + cid)?.hasAttribute('checked') || false; edit[m.id] = tok; }
      return m;
    };
    const threads = [...d.querySelectorAll('#comment-container > ol > li.comment')].map(li => {
      const kids = [...li.querySelectorAll('ol.comment-kids')].find(o => o.closest('li.comment') === li);
      const msgs = [msg(li), ...(kids ? [...kids.querySelectorAll(':scope > li.comment')].map(msg) : [])];
      const id = li.id.replace('comment-', '');
      return {
        kind: 'post', key: 'p' + id, id, mod: modId, title: msgs[0].txt.slice(0, 90) || '(empty comment)',
        msgs, last: Math.max(...msgs.map(m => m.time)),
      };
    });
    return { threads, edit, token: d.querySelector('a.submit-comment[data-csrf-token]')?.getAttribute('data-csrf-token') || '' };
  }

  function parseBugs(html, modId) {
    return [...dom(html).querySelectorAll('tr.mod-issue-row')].map(tr => {
      const id = tr.getAttribute('data-issue-id'), cell = c => tr.querySelector('td.table-bug-' + c);
      const act = p => tr.querySelector(`[id^="issue-${p}-action"]`)?.textContent || '';
      return {
        kind: 'bug', key: 'b' + id, id, mod: modId, title: tr.querySelector('a.issue-title')?.textContent.trim() || '(untitled)',
        version: (cell('version')?.textContent.replace(/\s+/g, ' ').trim() || '').replace(/^.*? - (?=Version)/, ''), status: cell('status')?.textContent.trim() || '', rowStatus: cell('status')?.textContent.trim() || '',
        priority: cell('priority')?.textContent.trim() || '', replies: parseInt(cell('replies')?.textContent) || 0,
        last: +cell('post')?.querySelector('time')?.getAttribute('data-date') || 0,
        private: /public/i.test(act('privacy')), closed: /re-open/i.test(act('lock')),
      };
    });
  }

  function parseReplies(html) {
    const d = dom(html), edit = {};
    const msgs = [...d.querySelectorAll('li.comment')].map(li => {
      const body = li.querySelector('.comment-content').cloneNode(true);
      body.querySelectorAll('time, .comment-reply, ul.comment-inline, script').forEach(n => n.remove());
      const t = li.querySelector('.comment-content time')?.getAttribute('datetime') || '';
      const avatar = avatarOf(li);
      const uid = uidOf(li.querySelector('.comment-name a')?.getAttribute('href')) || uidOf(avatar);
      const h = sanitize(body);
      const kind = li.id.startsWith('bug-issue') ? 'issue' : 'reply', num = li.id.replace(/^bug-(?:issue|reply)-tile-/, '');
      const m = {
        id: li.id.replace(/^bug-(issue|reply)-tile-/, kind === 'issue' ? 'i' : 'r'),
        user: li.querySelector('.comment-name')?.textContent.trim() || '?', avatar, mine: !!uid && uid === me(),
        time: t ? Math.floor(new Date(t.replace(' ', 'T')).getTime() / 1e3) : 0, html: h, txt: plain(h),
      };
      const ta = m.mine && li.querySelector(`#edit-bug-${kind}-post-${num}`), tok = li.querySelector(`a.edit-bug-${kind}[data-iid="${num}"]`)?.getAttribute('data-csrf-token');
      if (ta && tok) { m.raw = sourceOf(ta); edit[m.id] = tok; }
      return m;
    });
    return {
      msgs, edit, token: d.querySelector('a.add-bug-reply[data-csrf-token]')?.getAttribute('data-csrf-token') || '',
      statusCode: +d.querySelector('select.js-modbug-status option[selected]')?.value,
    };
  }

  // ---------- loading ----------
  const modState = id => (state.mods[id] ||= { threadId: null, posts: [], bugs: [], baselined: false });
  const findThread = key => state.modList.flatMap(([id]) => [...modState(id).posts, ...modState(id).bugs]).find(t => t.key === key);

  async function loadPosts(id) {
    const m = modState(id);
    // A mod has no comment thread until its first comment: its page says thread_id=0, and the thread gets a real id
    // later. Never keep the 0 (0.3.0 did, and the first comment on Game Tweaks never showed up): look at the mod page
    // again now and then (the Refresh button always does).
    if (!m.threadId || m.threadId === '0') {
      m.threadId = null;
      if (!ui.manual && Date.now() - (m.threadAt || 0) < THREAD_RECHECK_MS) { m.posts = []; return { threads: [], token: '', edit: {} }; }
      const tid = parseThreadId(await nx(`/${GAME}/mods/${id}`));
      if (tid === null) throw new Error('no comment thread id on the mod page');
      m.threadAt = Date.now();
      if (tid === '0') { m.posts = []; return { threads: [], token: '', edit: {} }; }
      m.threadId = tid;
      await sleep(GAP_MS);
    }
    const r = parsePosts(await nx(postsUrl(id, m.threadId)), id);
    m.posts = r.threads;
    return r;
  }
  const FMT = 2; // raise it when cached bug threads must be read again (2: own messages carry their editable source)
  function applyReplies(t, rep) {
    t.fmt = FMT; t.msgs = rep.msgs; t.replies = Math.max(0, rep.msgs.length - 1); t.last = Math.max(t.last, ...rep.msgs.map(m => m.time));
    if (Number.isInteger(rep.statusCode)) { t.statusCode = rep.statusCode; t.status = STATUSES.find(s => s[0] === rep.statusCode)?.[1] ?? t.status; }
  }

  async function loadBugs(id) {
    const m = modState(id), old = new Map(m.bugs.map(b => [b.id, b]));
    const rows = parseBugs(await nx(bugsUrl(id)), id), next = [];
    for (const r of rows) {
      const o = old.get(r.id);
      // a message edited on the site changes none of those three, so the cache is skipped when the user asked (Refresh, opening)
      // and for the thread that is open right now
      if (!ui.manual && !(ui.open && ui.sel === r.key) && o && o.fmt === FMT && o.msgs && o.replies === r.replies && o.last === r.last && o.rowStatus === r.rowStatus) { next.push({ ...r, fmt: FMT, msgs: o.msgs, status: o.status, statusCode: o.statusCode }); continue; }
      await sleep(GAP_MS);
      applyReplies(r, parseReplies(await repliesReq(r.id)));
      next.push(r);
    }
    m.bugs = next;
  }

  async function refreshAll(manual = false) {
    if (ui.busy) return;
    ui.busy = true; ui.manual = manual; ui.errors = []; state.lock = Date.now() + 3 * 60e3; save(); paint();
    let loaded = 0;
    try {
      const list = state.modList.map(m => [...m]); // the list can be edited while this runs
      for (let i = 0; i < list.length; i++) {
        const [id, name] = list[i];
        if (!listed(id)) continue;
        ui.progress = `${name} (${i + 1}/${list.length})`; paintStatus();
        try {
          await loadPosts(id); await sleep(GAP_MS); await loadBugs(id); loaded++;
          const m = modState(id); // a mod's first load counts as read, so a newly listed mod does not flood "New"
          if (!m.baselined) { for (const t of [...m.posts, ...m.bugs]) state.ack[t.key] = t.last; m.baselined = true; }
        }
        catch (e) { if (e.cloudflare) throw e; ui.errors.push(`${name}: ${e.message}`); }
        await sleep(GAP_MS);
      }
      if (loaded) state.lastRefresh = Date.now();
    } catch (e) {
      ui.errors.push(e.cloudflare ? 'Cloudflare wants a browser check: open any Nexus page, pass it, then refresh.' : e.message);
    } finally { state.lock = 0; state.pauseUntil = ui.errors.length ? Date.now() + ERROR_PAUSE_MS : 0; ui.busy = false; ui.manual = false; ui.progress = ''; if (loaded) announce(); for (const id of Object.keys(state.mods)) if (!listed(+id)) delete state.mods[id]; save(); paint(); }
  }

  // ---------- derived ----------
  const allThreads = () => state.modList.flatMap(([id]) => [...modState(id).posts, ...modState(id).bugs]).sort((a, b) => b.last - a.last);
  const lastMsg = t => t.msgs?.[t.msgs.length - 1];
  const hash = s => { let h = 0; for (let i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) | 0; return h; };
  const bodies = t => hash((t.msgs || []).map(m => m.html).join('\u0001')); // changes when any message is edited
  const isFinal = t => t.closed || FINAL.has(statusCode(t));
  const needs = t => { const m = lastMsg(t); return !!m && !m.mine && !isFinal(t) && (state.done[t.key] || 0) < t.last; };
  const unread = t => { const m = lastMsg(t); return !!m && !m.mine && (state.ack[t.key] || 0) < t.last; };
  const pinned = t => !!state.pins[t.key];
  const VIEWS = { needs, new: unread, bugs: t => t.kind === 'bug', all: () => true, pinned };
  const counts = list => ({ needs: list.filter(needs).length, new: list.filter(unread).length, bugs: list.filter(t => t.kind === 'bug' && !isFinal(t)).length, all: list.length, pinned: list.filter(pinned).length });

  // ---------- notifications ----------
  // The tab title carries the number of threads waiting for a reply (the number on the Mod Inbox button). A desktop
  // notification comes once for each new message from someone else, only when this tab is not the one in front, and
  // only after the bell in the header was pressed (that click is also what lets the browser ask for permission).
  const canNotify = () => typeof Notification !== 'undefined';
  const notifying = () => canNotify() && state.notify && Notification.permission === 'granted';
  function toast(title, body, onclick) {
    try {
      const n = new Notification(title, { body, tag: 'wd-mod-inbox', renotify: true });
      n.onclick = () => { n.close(); window.focus(); onclick?.(); };
    } catch { /* a browser that only shows notifications through a service worker */ }
  }
  function announce() {
    const fresh = allThreads().filter(t => unread(t) && (state.notified[t.key] || 0) < t.last);
    for (const t of fresh) state.notified[t.key] = t.last; // counted even when notifications are off: turning them on later shows only what comes after
    if (!fresh.length || !notifying() || document.hasFocus()) return;
    const one = fresh.length === 1 && fresh[0], m = one && lastMsg(one);
    toast(one ? `${modName(one.mod)}: ${one.title}` : `${fresh.length} new messages on your mods`,
      one ? `${m.user}: ${m.txt}`.slice(0, 200) : fresh.slice(0, 4).map(t => `${modName(t.mod)}: ${t.title}`).join('\n'),
      () => { ui.mod = 'all'; ui.view = 'new'; open(); if (one) select(one.key); });
  }
  async function toggleBell() {
    if (!canNotify()) return;
    if (Notification.permission === 'denied') { ui.errors = ['Notifications are blocked for nexusmods.com: allow them in the browser\'s site settings (the icon left of the address), then press the bell again.']; paint(); return; }
    const wasOn = notifying();
    if (Notification.permission === 'default') { try { await Notification.requestPermission(); } catch { /* stays off */ } }
    state.notify = Notification.permission === 'granted' && !wasOn;
    save(); paint();
    if (state.notify) toast('Notifications are on', 'You will see new messages on your mods here.', () => open());
  }

  // ---------- sending ----------
  const encLen = text => encodeURIComponent(text).length;
  const lenOf = (t, text) => t.kind === 'post' ? encLen(text) : text.length; // the site counts comments after encoding
  // Send / Save is off while busy, empty, too long, or (when editing) unchanged
  const blocked = (t, text) => ui.sending || !text.trim() || lenOf(t, text) > MAX_LEN || (!!ui.edit && text.trim() === ui.edit.orig.trim());

  async function send(t, text) {
    if (lenOf(t, text) > MAX_LEN) throw new Error(`Too long (${lenOf(t, text)}/${MAX_LEN})`);
    if (t.kind === 'post') {
      const r = await loadPosts(t.mod);
      if (!r.token) throw new Error('No reply token on the page: are you logged in?');
      const res = await nx('/mod/comment', form({ game_id: GAME_ID, object_id: t.mod, thread_id: modState(t.mod).threadId, post: encodeURIComponent(text), use_emo: 0, parent_id: t.id, _token: r.token }));
      if (Number(res.trim()) !== 1) throw new Error(plain(res) || 'Nexus refused the comment');
      await loadPosts(t.mod);
    } else {
      const rep = parseReplies(await repliesReq(t.id));
      if (!rep.token) throw new Error('No reply token on the page: are you logged in?');
      let j; const res = await nx(`/mod_bug/${t.id}/reply`, form({ content: text, _token: rep.token }));
      try { j = JSON.parse(res); } catch { throw new Error('Unexpected answer from Nexus'); }
      if (j.status !== true) throw new Error(plain(j.message || '') || 'Nexus refused the reply');
      applyReplies(t, parseReplies(await repliesReq(t.id)));
    }
    const fresh = findThread(t.key);
    if (fresh) state.ack[t.key] = state.done[t.key] = fresh.last;
  }

  // Edits copy the site: a PUT with the message's bare number, a fresh token read just before.
  async function editMessage(t, m, text) {
    if (lenOf(t, text) > MAX_LEN) throw new Error(`Too long (${lenOf(t, text)}/${MAX_LEN})`);
    const n = m.id.slice(1), gone = 'Nexus no longer offers editing for this message: Refresh and try again.';
    if (t.kind === 'post') {
      const tok = (await loadPosts(t.mod)).edit[m.id];
      if (!tok) throw new Error(gone);
      const res = await nx('/mod/comment', form({ comment_id: n, use_emo: m.emo ? 1 : 0, post: encodeURIComponent(text), _token: tok }), 'PUT');
      let j = null; try { j = JSON.parse(res); } catch { /* a plain answer is the error text, an empty one is success */ }
      const err = j && typeof j === 'object' ? j.errors : res;
      const msg = Array.isArray(err) ? err.join(' ') : String(err ?? '');
      if (msg.trim()) throw new Error(plain(msg) || 'Nexus refused the edit');
      await loadPosts(t.mod);
    } else {
      const tok = parseReplies(await repliesReq(t.id)).edit[m.id];
      if (!tok) throw new Error(gone);
      const res = await nx(m.id[0] === 'i' ? `/mod_bug/${n}` : `/mod_bug/reply/${n}`, form({ content: text, _token: tok }), 'PUT');
      let j; try { j = JSON.parse(res); } catch { throw new Error('Unexpected answer from Nexus'); }
      if (j.status !== true) throw new Error(plain(j.message || '') || 'Nexus refused the edit');
      // the site swaps the tile from the answer into the page: do the same, and check what the thread listing now says
      const tile = parseReplies(String(j.html || '')).msgs.find(x => x.id === m.id);
      const rep = parseReplies(await repliesReq(t.id)), listed = rep.msgs.find(x => x.id === m.id);
      applyReplies(t, rep);
      if (tile && typeof tile.raw === 'string' && listed?.raw !== tile.raw) t.msgs = t.msgs.map(x => x.id === m.id ? tile : x); // the listing is behind
      const norm = v => String(v).replace(/\r\n?/g, '\n').trim(), got = (tile || listed)?.raw;
      if (typeof got === 'string' && norm(got) !== norm(text)) ui.sendErr = 'Nexus said saved, but the text it shows is not what you wrote. Reload the Nexus page to check.';
    }
  }

  async function setStatus(t, code) {
    await nx('/Bugs?ChangeBugStatus', form({ issue_id: t.id, status: code }));
    applyReplies(t, parseReplies(await repliesReq(t.id)));
  }

  // ---------- UI ----------
  const IC = {
    refresh: '<polyline points="23 4 23 10 17 10"/><polyline points="1 20 1 14 7 14"/><path d="M3.51 9a9 9 0 0 1 14.85-3.36L23 10M1 14l4.64 4.36A9 9 0 0 0 20.49 15"/>',
    x: '<line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/>',
    post: '<path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/>',
    bug: '<path d="m8 2 1.88 1.88M14.12 3.88 16 2M9 7.13v-1a3 3 0 1 1 6 0v1"/><path d="M12 20c-3.3 0-6-2.7-6-6v-3a4 4 0 0 1 4-4h4a4 4 0 0 1 4 4v3c0 3.3-2.7 6-6 6"/><path d="M12 20v-9M6.53 9C4.6 8.8 3 7.1 3 5M6 13H2M3 21c0-2.1 1.7-3.9 3.8-4M20.97 5c0 2.1-1.6 3.8-3.5 4M22 13h-4M17.2 17c2.1.1 3.8 1.9 3.8 4"/>',
    pin: '<line x1="12" y1="17" x2="12" y2="22"/><path d="M5 17h14v-1.76a2 2 0 0 0-1.11-1.79l-1.78-.9A2 2 0 0 1 15 10.76V6h1a2 2 0 0 0 0-4H8a2 2 0 0 0 0 4h1v4.76a2 2 0 0 1-1.11 1.79l-1.78.9A2 2 0 0 0 5 15.24Z"/>',
    eye: '<path d="M2 12s3-7 10-7 10 7 10 7-3 7-10 7-10-7-10-7z"/><circle cx="12" cy="12" r="3"/>',
    edit: '<path d="M12 20h9"/><path d="M16.5 3.5a2.12 2.12 0 0 1 3 3L7 19l-4 1 1-4L16.5 3.5z"/>',
    ext: '<path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/><polyline points="15 3 21 3 21 9"/><line x1="10" y1="14" x2="21" y2="3"/>',
    check: '<polyline points="20 6 9 17 4 12"/>',
    send: '<line x1="22" y1="2" x2="11" y2="13"/><polygon points="22 2 15 22 11 13 2 9 22 2"/>',
    search: '<circle cx="11" cy="11" r="8"/><line x1="21" y1="21" x2="16.65" y2="16.65"/>',
    quote: '<path d="M3 21c3 0 7-1 7-8V5c0-1.25-.756-2.017-2-2H4c-1.25 0-2 .75-2 1.972V11c0 1.25.75 2 2 2 1 0 1 0 1 1v1c0 1-1 2-2 2s-1 .008-1 1.031V20c0 1 0 1 1 1z"/><path d="M15 21c3 0 7-1 7-8V5c0-1.25-.757-2.017-2-2h-4c-1.25 0-2 .75-2 1.972V11c0 1.25.75 2 2 2h.75c0 2.25.25 4-2.75 4v3c0 1 0 1 1 1z"/>',
    code: '<polyline points="16 18 22 12 16 6"/><polyline points="8 6 2 12 8 18"/>',
    link: '<path d="M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71"/><path d="M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"/>',
    image: '<rect x="3" y="3" width="18" height="18" rx="2" ry="2"/><circle cx="8.5" cy="8.5" r="1.5"/><polyline points="21 15 16 10 5 21"/>',
    video: '<polygon points="23 7 16 12 23 17 23 7"/><rect x="1" y="5" width="15" height="14" rx="2" ry="2"/>',
    ul: '<line x1="8" y1="6" x2="21" y2="6"/><line x1="8" y1="12" x2="21" y2="12"/><line x1="8" y1="18" x2="21" y2="18"/><line x1="3" y1="6" x2="3.01" y2="6"/><line x1="3" y1="12" x2="3.01" y2="12"/><line x1="3" y1="18" x2="3.01" y2="18"/>',
    ol: '<line x1="10" y1="6" x2="21" y2="6"/><line x1="10" y1="12" x2="21" y2="12"/><line x1="10" y1="18" x2="21" y2="18"/><path d="M4 6h1v4"/><path d="M4 10h2"/><path d="M6 18H4c0-1 2-2 2-3s-1-1.5-2-1"/>',
    left: '<line x1="17" y1="10" x2="3" y2="10"/><line x1="21" y1="6" x2="3" y2="6"/><line x1="21" y1="14" x2="3" y2="14"/><line x1="17" y1="18" x2="3" y2="18"/>',
    center: '<line x1="18" y1="10" x2="6" y2="10"/><line x1="21" y1="6" x2="3" y2="6"/><line x1="21" y1="14" x2="3" y2="14"/><line x1="18" y1="18" x2="6" y2="18"/>',
    right: '<line x1="21" y1="10" x2="7" y2="10"/><line x1="21" y1="6" x2="3" y2="6"/><line x1="21" y1="14" x2="3" y2="14"/><line x1="21" y1="18" x2="7" y2="18"/>',
    eraser: '<path d="m7 21-4.3-4.3c-1-1-1-2.5 0-3.4l9.6-9.6c1-1 2.5-1 3.4 0l5.6 5.6c1 1 1 2.5 0 3.4L13 21"/><path d="M22 21H7"/><path d="m5 11 9 9"/>',
    bell: '<path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.73 21a2 2 0 0 1-3.46 0"/>',
    gear: '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1 0 2.83 2 2 0 0 1-2.83 0l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-2 2 2 2 0 0 1-2-2v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 0 1-2.83 0 2 2 0 0 1 0-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1-2-2 2 2 0 0 1 2-2h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 0 1 0-2.83 2 2 0 0 1 2.83 0l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 2-2 2 2 0 0 1 2 2v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 0 1 2.83 0 2 2 0 0 1 0 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 2 2 2 2 0 0 1-2 2h-.09a1.65 1.65 0 0 0-1.51 1z"/>',
    inbox: '<polyline points="22 12 16 12 14 15 10 15 8 12 2 12"/><path d="M5.45 5.11 2 12v6a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-6l-3.45-6.89A2 2 0 0 0 16.76 4H7.24a2 2 0 0 0-1.79 1.11z"/>',
  };
  const icon = (n, cls = '') => `<svg class="ic ${cls}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${IC[n]}</svg>`;

  // The same toolbar as the site's comment editor (bold ... remove formatting), writing the same BBCode.
  const COLORS = '#000000,#444444,#666666,#999999,#b6b6b6,#cccccc,#d8d8d8,#efefef,#f4f4f4,#ffffff,#ff0000,#980000,#ff7700,#ffff00,#00ff00,#00ffff,#1e84cc,#0000ff,#9900ff,#ff00ff,#f4cccc,#dbb0a7,#fce5cd,#fff2cc,#d9ead3,#d0e0e3,#c9daf8,#cfe2f3,#d9d2e9,#ead1dc,#ea9999,#dd7e6b,#f9cb9c,#ffe599,#b6d7a8,#a2c4c9,#a4c2f4,#9fc5e8,#b4a7d6,#d5a6bd,#e06666,#cc4125,#f6b26b,#ffd966,#93c47d,#76a5af,#6d9eeb,#6fa8dc,#8e7cc3,#c27ba0,#cc0000,#a61c00,#e69138,#f1c232,#6aa84f,#45818e,#3c78d8,#3d85c6,#674ea7,#a64d79,#900000,#85200c,#b45f06,#bf9000,#38761d,#134f5c,#1155cc,#0b5394,#351c75,#741b47,#660000,#5b0f00,#783f04,#7f6000,#274e13,#0c343d,#1c4587,#073763,#20124d,#4c1130'.split(',');
  const SIZES = [[1, 'Very small'], [2, 'Small'], [3, 'Normal'], [4, 'Big'], [5, 'Very big'], [6, 'Extra big']];
  const FONTS = ['Arial', 'Comic Sans MS', 'Courier New', 'Georgia', 'Lucida Sans Unicode', 'Tahoma', 'Times New Roman', 'Trebuchet MS', 'Verdana'];
  const WRAP = { b: 'b', i: 'i', u: 'u', s: 's', code: 'code', quote: 'quote', left: 'left', center: 'center', right: 'right' };
  const tbBtn = (f, title, inner) => `<button type="button" data-a="fmt" data-f="${f}" title="${title}">${inner}</button>`;
  const TOOLBAR = `<div class="tb">
    ${tbBtn('b', 'Bold (Ctrl+B)', '<b>B</b>')}${tbBtn('i', 'Italic (Ctrl+I)', '<i>I</i>')}${tbBtn('u', 'Underline (Ctrl+U)', '<u>U</u>')}${tbBtn('s', 'Strikethrough', '<s>S</s>')}${tbBtn('code', 'Code', icon('code'))}${tbBtn('quote', 'Quote', icon('quote'))}
    <span class="sep"></span>${tbBtn('img', 'Image (direct link)', icon('image'))}${tbBtn('video', 'YouTube video', icon('video'))}${tbBtn('link', 'Link', icon('link'))}
    <span class="sep"></span>${tbBtn('ul', 'Bullet list', icon('ul'))}${tbBtn('ol', 'Numbered list', icon('ol'))}
    <span class="sep"></span><button type="button" data-a="colors" title="Text colour"><b class="aco">A</b></button>
    <select data-a="size" title="Text size"><option value="">Size</option>${SIZES.map(([n, l]) => `<option value="${n}">${l}</option>`).join('')}</select>
    <select data-a="font" title="Font"><option value="">Font</option>${FONTS.map(f => `<option>${f}</option>`).join('')}</select>
    <span class="sep"></span>${tbBtn('left', 'Align left', icon('left'))}${tbBtn('center', 'Align centre', icon('center'))}${tbBtn('right', 'Align right', icon('right'))}
    <span class="sep"></span>${tbBtn('clear', 'Remove formatting (selection, or everything)', icon('eraser'))}
    <button type="button" class="pvbtn" data-a="preview" title="See how the message will look on the site">${icon('eye')}<span>Preview</span></button>
    <div class="swatches" hidden>${COLORS.map(c => `<button type="button" class="sw" data-a="color" data-c="${c}" title="${c}" style="background:${c}"></button>`).join('')}</div></div>
    <div class="ask" id="ask" hidden><input id="askin" autocomplete="off"><button type="button" class="btn pri" data-a="askok">Add</button><button type="button" class="btn icon" data-a="askno" title="Cancel">${icon('x')}</button><span class="err" id="askerr"></span></div>`;
  const hint = (len, saving) => `${len}/${MAX_LEN} · Select text, then use the buttons above · Ctrl+Enter ${saving ? 'saves' : 'sends'}`;

  const CSS = `
:host{all:initial}
*{box-sizing:border-box}
.ui{font:14px/1.45 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;color:#e6e9ef;--bg:#0d1017;--p1:#131824;--p2:#1a2131;--line:#243044;--mut:#8b95a7;--acc:#e8963a;--ok:#3fb27f;--bad:#e5534b;--blue:#5b9dff}
.ic{width:16px;height:16px;flex:none}
button{font:inherit;color:inherit;cursor:pointer}
.launch{position:fixed;left:18px;bottom:18px;z-index:2147482000;display:flex;align-items:center;gap:8px;padding:9px 14px;border:1px solid #3a4660;border-radius:999px;background:#151b28;color:#e6e9ef;box-shadow:0 6px 24px #0008}
.launch:hover{background:#1c2434;border-color:var(--acc)}
.badge{min-width:20px;padding:0 6px;border-radius:999px;background:var(--acc);color:#1a1205;font-weight:700;font-size:12px;text-align:center}
.badge:empty,.badge[data-n="0"]{display:none}
.overlay{position:fixed;inset:0;z-index:2147483000;background:#05070bd9;backdrop-filter:blur(4px);display:none;padding:2.5vh 2vw}
.overlay.on{display:block}
.app{height:100%;display:grid;grid-template-columns:262px 400px minmax(0,1fr);grid-template-rows:auto 1fr;background:var(--bg);border:1px solid var(--line);border-radius:16px;overflow:hidden;box-shadow:0 30px 90px #000a}
header{grid-column:1/-1;display:flex;align-items:center;gap:14px;padding:12px 18px;background:linear-gradient(180deg,#171e2d,#121826);border-bottom:1px solid var(--line)}
header h1{font-size:16px;margin:0;font-weight:650;letter-spacing:.2px;display:flex;align-items:center;gap:9px}
header h1 small{font-weight:400;color:var(--mut);font-size:12px}
.search{position:relative;flex:1;max-width:340px;margin-left:10px}
.search .ic{position:absolute;left:11px;top:9px;color:var(--mut)}
.search input{width:100%;padding:7px 10px 7px 34px;border-radius:9px;border:1px solid var(--line);background:#0d1220;color:inherit;font:inherit;outline:none}
.search input:focus{border-color:var(--acc)}
.spacer{flex:1}
.status{color:var(--mut);font-size:12.5px}
.status.err{color:var(--bad)}
.btn{display:inline-flex;align-items:center;gap:7px;padding:7px 12px;border:1px solid var(--line);border-radius:9px;background:var(--p2);font-size:13px}
.btn:hover{border-color:#3a4a66;background:#202a3d}
.btn.pri{background:var(--acc);border-color:var(--acc);color:#1b1204;font-weight:650}
.btn.pri:hover{filter:brightness(1.08)}
.btn[disabled]{opacity:.5;cursor:default}
.btn.icon{padding:7px 9px}
.spin .ic{animation:sp 1s linear infinite}
@keyframes sp{to{transform:rotate(360deg)}}
.side{background:var(--p1);border-right:1px solid var(--line);padding:12px 8px;overflow:auto}
.side h2{display:flex;align-items:center;justify-content:space-between;margin:6px 10px 8px;font-size:11px;letter-spacing:.9px;text-transform:uppercase;color:var(--mut);font-weight:600}
button.go{border:0;background:none}
.side h2 .go{margin:0}
.mrow{display:flex;align-items:center;gap:6px;padding:3px 6px}
.mid{flex:none;width:30px;text-align:right;color:var(--mut);font-size:12px}
.mrow input{min-width:0;padding:6px 8px;border:1px solid var(--line);border-radius:8px;background:var(--p2);color:inherit;font:inherit;font-size:13px}
.mrow input:focus{outline:0;border-color:var(--acc)}
.mrow .mname{flex:1}
#addid{width:60px}
.mrow .btn.pri{padding:6px 10px}
.side .err{padding:2px 12px;color:var(--bad);font-size:12.5px}
.side .err:empty{display:none}
.modrow{display:flex;align-items:center;border-radius:9px}
.modrow:hover{background:#1a2233}
.modrow.on{background:#222c42}
.mod{display:flex;align-items:center;gap:9px;flex:1;min-width:0;padding:8px 10px;border:0;border-radius:9px;background:none;text-align:left}
.go{display:grid;place-items:center;flex:none;width:28px;height:28px;margin-right:4px;border-radius:7px;color:var(--mut)}
.go:hover{background:#2c3858;color:#fff}
.dot{width:9px;height:9px;border-radius:50%;flex:none}
.mod .nm{flex:1;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.pill{padding:1px 7px;border-radius:999px;font-size:11.5px;font-weight:650;background:#2a3550;color:#c8d2e6}
.pill.acc{background:#3a2a12;color:var(--acc)}
.pill.blue{background:#182c4d;color:var(--blue)}
.list{display:flex;flex-direction:column;min-height:0;min-width:0;border-right:1px solid var(--line);background:#0f131c}
.tabs{display:flex;gap:4px;padding:10px 10px 8px;border-bottom:1px solid var(--line)}
.tab{flex:1;padding:7px 4px;border:0;border-radius:8px;background:none;color:var(--mut);font-size:13px;white-space:nowrap}
.tab:hover{background:#171e2d}
.tab.on{background:#222c42;color:#fff}
.tab.pin{flex:none;display:inline-flex;align-items:center;gap:1px;padding:7px 10px}
.tab.pin .ic{width:15px;height:15px}
.pinmark{display:inline-flex;color:var(--acc)}
.pinmark .ic{width:13px;height:13px;fill:currentColor}
.btn.on{border-color:#6b5320;background:#2a2212;color:var(--acc)}
.btn.on .ic{fill:currentColor}
.tab b{margin-left:4px;font-weight:650;color:var(--acc)}
.rows{overflow:auto;flex:1;padding:8px}
.row{display:block;width:100%;text-align:left;padding:11px 12px;margin-bottom:6px;border:1px solid transparent;border-radius:11px;background:#141a27}
.row:hover{border-color:#2d3b57}
.row.on{background:#1c2638;border-color:#34476b}
.row .top{display:flex;align-items:center;gap:8px;margin-bottom:4px}
.chip{display:inline-flex;align-items:center;gap:5px;padding:1px 8px 1px 7px;border-radius:999px;font-size:11.5px;font-weight:600}
.row .when{margin-left:auto;color:var(--mut);font-size:12px;white-space:nowrap}
.row .ttl{font-weight:500;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.row.un .ttl{font-weight:700;color:#fff}
.row .pre{color:var(--mut);font-size:13px;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden;margin-top:2px}
.row .meta{display:flex;align-items:center;gap:7px;margin-top:7px;font-size:12px;color:var(--mut)}
.flag{padding:1px 7px;border-radius:6px;font-size:11px;font-weight:650}
.flag.need{background:#3a2a12;color:var(--acc)}
.flag.ok{background:#12301f;color:var(--ok)}
.flag.bad{background:#3b1816;color:var(--bad)}
.flag.mut{background:#232b3d;color:#a9b4c9}
.newdot{width:8px;height:8px;border-radius:50%;background:var(--blue);flex:none}
.empty{display:flex;flex-direction:column;align-items:center;justify-content:center;gap:10px;height:100%;color:var(--mut);text-align:center;padding:30px}
.empty .ic{width:42px;height:42px;color:#33425f}
.detail{display:flex;flex-direction:column;min-height:0;min-width:0;background:var(--bg)}
.dhead{padding:16px 22px 12px;border-bottom:1px solid var(--line);background:#101521}
.dhead h2{margin:6px 0 8px;font-size:18px;font-weight:650;overflow-wrap:anywhere}
.dhead .acts{display:flex;flex-wrap:wrap;align-items:center;gap:8px;margin-top:10px}
.dhead a.btn{color:inherit;text-decoration:none}
select.sel{padding:6px 9px;border-radius:9px;border:1px solid var(--line);background:var(--p2);color:inherit;font:inherit}
.msgs{flex:1;overflow:auto;padding:18px 22px}
.msg{display:flex;gap:12px;margin-bottom:16px}
.av{width:38px;height:38px;border-radius:50%;background:#26324a;flex:none;object-fit:cover}
.av.ini{display:flex;align-items:center;justify-content:center;font-weight:700;color:#d6deee}
.bub{flex:1;min-width:0;padding:11px 14px;border:1px solid var(--line);border-radius:4px 14px 14px 14px;background:var(--p1)}
.msg.mine .bub{background:#1d2436;border-color:#3b3550;border-left:3px solid var(--acc)}
.who{display:flex;align-items:baseline;gap:8px;margin-bottom:4px}
.who b{font-weight:650}
.who span{color:var(--mut);font-size:12px}
.who .you{background:#3a2a12;color:var(--acc);padding:0 6px;border-radius:5px;font-size:11px;font-weight:650}
.medit{display:inline-flex;align-items:center;gap:5px;margin-left:auto;padding:1px 8px;border:0;border-radius:6px;background:none;color:var(--mut);font-size:12px}
.medit:hover{background:#2a3550;color:#fff}
.medit .ic{width:13px;height:13px}
.msg.editing .bub{box-shadow:0 0 0 2px var(--acc)}
.composer.editing{border-top-color:var(--acc)}
.ebar{display:flex;align-items:center;gap:8px;margin-bottom:9px;color:var(--acc);font-size:12.5px;font-weight:650}
.body{overflow-wrap:anywhere;word-break:break-word}
.body img{max-width:100%;max-height:340px;border-radius:8px;margin:6px 0;display:block}
.body a{color:var(--blue)}
.body blockquote{margin:6px 0;padding:6px 12px;border-left:3px solid #35466a;color:#aab6cc;background:#101623;border-radius:0 8px 8px 0}
.body pre,.body code{background:#0b0f18;border-radius:6px;padding:1px 5px;font-family:ui-monospace,Consolas,monospace;font-size:12.5px}
.body pre,.body code{white-space:pre-wrap;overflow-wrap:anywhere}
.body pre{padding:8px 10px}
.composer{border-top:1px solid var(--line);padding:12px 22px 16px;background:#101521}
.composer textarea{width:100%;min-height:78px;max-height:70vh;resize:vertical;padding:10px 12px;border-radius:11px;border:1px solid var(--line);background:#0b101b;color:inherit;font:inherit;outline:none}
.composer textarea:focus{border-color:var(--acc)}
.crow{display:flex;align-items:center;gap:10px;margin-top:9px;color:var(--mut);font-size:12.5px}
.crow .err{color:var(--bad)}
.crow .okmsg{color:var(--ok)}
.tb{display:flex;flex-wrap:wrap;align-items:center;gap:2px;margin-bottom:8px;position:relative}
.tb>button{min-width:27px;height:28px;padding:0 4px;display:inline-flex;align-items:center;justify-content:center;border:0;border-radius:7px;background:none;color:#c3cde0;font-size:14px}
.tb>button:hover{background:#222c42;color:#fff}
.tb>.pvbtn{margin-left:auto;gap:6px;padding:0 10px;font-size:12.5px;border:1px solid var(--line)}
.tb>.pvbtn.on{background:#2b2210;border-color:var(--acc);color:var(--acc)}
.composer.pv .tb>button:not(.pvbtn),.composer.pv .tb select{opacity:.3;pointer-events:none}
.pvbox{min-height:78px;max-height:50vh;overflow:auto;padding:10px 12px;border-radius:11px;border:1px dashed var(--acc);background:#0b101b}
.pvbox[hidden],.composer textarea[hidden]{display:none}
.pvbox .hint{padding:0}
.pvbox a.yt{display:inline-block;padding:6px 10px;border:1px solid var(--line);border-radius:8px;background:#101623}
.body ul,.body ol{margin:6px 0;padding-left:24px}
.body table{border-collapse:collapse;margin:6px 0}
.body td{border:1px solid var(--line);padding:4px 8px}
.tb .sep{width:1px;height:18px;background:var(--line);margin:0 3px}
.tb select{height:28px;max-width:78px;padding:0 3px;border:1px solid var(--line);border-radius:7px;background:var(--p2);color:#c3cde0;font:inherit;font-size:12.5px;margin-left:2px}
.aco{border-bottom:3px solid var(--acc);line-height:1;padding:0 2px}
.swatches{position:absolute;left:0;bottom:34px;z-index:5;display:grid;grid-template-columns:repeat(10,20px);gap:3px;padding:9px;border:1px solid var(--line);border-radius:11px;background:#0f1522;box-shadow:0 12px 36px #000c}
.swatches[hidden],.ask[hidden],.btn[hidden]{display:none}
.sw{width:20px;height:20px;padding:0;border:1px solid #0007;border-radius:4px}
.sw:hover{outline:2px solid var(--acc);outline-offset:1px}
.ask{display:flex;align-items:center;gap:8px;margin-bottom:8px}
.ask input{flex:1;padding:7px 10px;border-radius:9px;border:1px solid var(--line);background:#0b101b;color:inherit;font:inherit;outline:none}
.ask input:focus{border-color:var(--acc)}
.ask .err{color:var(--bad);font-size:12.5px}
.banner{margin:10px 8px 0;padding:9px 12px;border:1px solid #5a2a27;background:#2a1517;color:#ffb4ae;border-radius:10px;font-size:13px}
.hint{color:var(--mut);font-size:12px;padding:8px 12px}
@media (max-width:1150px){.app{grid-template-columns:224px 330px minmax(0,1fr)}}
@media (max-width:900px){.app{grid-template-columns:1fr}.side,.detail{display:none}.ui.det .list{display:none}.ui.det .detail{display:flex}}
`;

  const host = document.createElement('div');
  host.id = 'wd-mod-inbox';
  const root = host.attachShadow({ mode: 'open' });
  root.innerHTML = `<style>${CSS}</style><div class="ui" id="ui">
    <button class="launch" data-a="open" title="Posts and bug reports on my mods (v${VERSION})">${icon('inbox')}<span>Mod Inbox</span><b class="badge" id="badge"></b></button>
    <div class="overlay" id="ov"><div class="app">
      <header>
        <h1>${icon('inbox')}Mod Inbox <small>Dune: Awakening · v${VERSION}</small></h1>
        <label class="search">${icon('search')}<input id="q" placeholder="Search posts and bugs" autocomplete="off"></label>
        <span class="spacer"></span><span class="status" id="status"></span>
        <button class="btn icon" id="bell" data-a="bell">${icon('bell')}</button>
        <button class="btn" id="rf" data-a="refresh">${icon('refresh')}<span>Refresh</span></button>
        <button class="btn" data-a="readall" title="Mark everything as read">${icon('check')}<span>Mark all read</span></button>
        <button class="btn icon" data-a="close" title="Close (Esc)">${icon('x')}</button>
      </header>
      <aside class="side" id="side"></aside>
      <section class="list"><div class="tabs" id="tabs"></div><div id="banner"></div><div class="rows" id="rows"></div></section>
      <section class="detail" id="detail"></section>
    </div></div></div>`;
  const $ = id => root.getElementById(id);

  const modChip = id => `<span class="chip" style="background:hsl(${modHue(id)} 55% 20%);color:hsl(${modHue(id)} 80% 74%)"><span class="dot" style="background:hsl(${modHue(id)} 75% 60%)"></span>${esc(modName(id))}</span>`;
  const statusFlag = t => {
    const c = statusCode(t), cls = FINAL.has(c) ? (c === 3 || c === 5 ? 'ok' : 'mut') : c === 0 ? 'bad' : 'need';
    return `<span class="flag ${t.closed ? 'mut' : cls}">${esc(t.closed ? 'Closed' : t.status)}</span>`;
  };

  function visible() {
    const q = ui.q.trim().toLowerCase();
    return allThreads().filter(t => (ui.mod === 'all' || t.mod === +ui.mod) && VIEWS[ui.view](t)
      && (!q || (t.title + ' ' + (t.msgs || []).map(m => m.user + ' ' + m.txt).join(' ')).toLowerCase().includes(q)));
  }

  // The list of mods is a setting: the gear next to "Mods" turns the list into an editor (id + name, add, remove).
  function paintManage() {
    const sig = JSON.stringify(state.modList);
    if (sig === ui.sideSig) return; // a repaint in the background must not wipe what is being typed
    ui.sideSig = sig;
    $('side').innerHTML = `<h2>Mods<button class="go" data-a="manage" title="Done">${icon('check')}</button></h2>
      ${state.modList.map(([id, n]) => `<div class="mrow"><span class="mid">${id}</span><input class="mname" data-a="rename" data-id="${id}" value="${esc(n)}" maxlength="40" aria-label="Name of mod ${id}"><button class="go" data-a="remove" data-id="${id}" title="Remove ${esc(n)} from the inbox">${icon('x')}</button></div>`).join('')}
      <div class="mrow"><input id="addid" placeholder="Id" inputmode="numeric" maxlength="9" aria-label="Id of the mod to add"><input id="addname" class="mname" placeholder="Name" maxlength="40" aria-label="Name of the mod to add"><button class="btn pri" data-a="addmod">Add</button></div>
      <div class="err" id="maerr"></div>
      <div class="hint">The id is the number at the end of the mod's Nexus address (…/mods/132). The list is saved in this browser.</div>`;
  }
  function addMod() {
    const id = $('addid').value.trim(), name = $('addname').value.trim(), err = m => { $('maerr').textContent = m; };
    if (!/^\d{1,9}$/.test(id) || +id === 0) return err('Enter the id as a number, like 132.');
    if (listed(id)) return err('That mod is already in the list.');
    if (!name) return err('Give the mod a name.');
    state.modList.push([+id, name]); save(); paint();
    refreshAll(true); // reads the new mod (and the others again); does nothing if a refresh is running, the next one picks it up
  }
  function removeMod(id) {
    state.modList = state.modList.filter(m => m[0] !== id); delete state.mods[id];
    if (String(ui.mod) === String(id)) ui.mod = 'all';
    save(); paint();
  }
  function renameMod(input) {
    const m = state.modList.find(x => x[0] === +input.dataset.id), v = input.value.trim();
    if (!m) return;
    if (v) { m[1] = v; save(); paint(); } else input.value = m[1]; // a mod needs a name
  }

  function paintSide() {
    if (ui.manage) return paintManage();
    ui.sideSig = null;
    const all = allThreads();
    const row = (id, label, list, hue) => {
      const c = counts(list);
      const go = hue == null ? '' : `<a class="go" href="${esc(modUrl(id))}" target="_blank" rel="noopener" title="Open ${esc(label)} on Nexus">${icon('ext')}</a>`;
      return `<div class="modrow ${String(ui.mod) === String(id) ? 'on' : ''}"><button class="mod" data-a="mod" data-id="${id}"><span class="dot" style="background:${hue == null ? '#7b88a3' : `hsl(${hue} 75% 60%)`}"></span><span class="nm">${esc(label)}</span>${c.needs ? `<span class="pill acc" title="Waiting for your reply">${c.needs}</span>` : ''}${c.new ? `<span class="pill blue" title="New since you last looked">${c.new}</span>` : ''}</button>${go}</div>`;
    };
    $('side').innerHTML = `<h2>Mods<button class="go" data-a="manage" title="Add or remove mods">${icon('gear')}</button></h2>${row('all', 'All mods', all, null)}${state.modList.map(([id, n]) => row(id, n, all.filter(t => t.mod === id), modHue(id))).join('')}
      <div class="hint">Page 1 of each Posts and Bugs tab is checked: older threads are not, pinned ones included.</div>`;
  }

  function paintTabs() {
    const base = allThreads().filter(t => ui.mod === 'all' || t.mod === +ui.mod), c = counts(base);
    const tab = (v, l, n, hot, tip = '') => `<button class="tab ${v === 'pinned' ? 'pin' : ''} ${ui.view === v ? 'on' : ''}" data-a="view" data-v="${v}"${tip ? ` title="${tip}" aria-label="${tip}"` : ''}>${l}${n ? `<b${hot ? '' : ' style="color:#8b95a7"'}>${n}</b>` : ''}</button>`;
    $('tabs').innerHTML = tab('needs', 'Needs reply', c.needs, 1) + tab('new', 'New', c.new, 1) + tab('bugs', 'Bugs', c.bugs, 0) + tab('all', 'All', c.all, 0) + tab('pinned', icon('pin'), c.pinned, 0, 'Pinned');
  }

  function paintRows() {
    const list = visible(), top = $('rows').scrollTop;
    if (!list.length) {
      const first = !state.lastRefresh;
      $('rows').innerHTML = `<div class="empty">${icon('inbox')}<div>${first ? (ui.busy ? 'Reading your mod pages…' : 'Nothing loaded yet. Press Refresh.') : ui.view === 'needs' ? 'All caught up. Nothing is waiting for a reply.' : ui.view === 'pinned' ? 'Nothing pinned. Open a thread and press Pin to keep it here.' : 'Nothing here.'}</div></div>`;
      return;
    }
    $('rows').innerHTML = list.map(t => {
      const m = lastMsg(t), un = unread(t), nd = needs(t);
      return `<button class="row ${un ? 'un' : ''} ${ui.sel === t.key ? 'on' : ''}" data-a="sel" data-k="${t.key}">
        <div class="top">${modChip(t.mod)}<span class="chip" style="background:#1f2740;color:#9fb0d6">${icon(t.kind === 'bug' ? 'bug' : 'post')}${t.kind === 'bug' ? 'Bug' : 'Post'}</span>${pinned(t) ? `<span class="pinmark" title="Pinned">${icon('pin')}</span>` : ''}<span class="when" title="${esc(full(t.last))}">${ago(t.last)}</span></div>
        <div class="ttl">${un ? '<span class="newdot" style="display:inline-block;margin-right:7px"></span>' : ''}${esc(t.title)}</div>
        ${m ? `<div class="pre">${esc(m.mine ? 'You: ' : m.user + ': ')}${esc(m.txt)}</div>` : ''}
        <div class="meta">${t.kind === 'bug' ? statusFlag(t) : ''}${nd ? '<span class="flag need">Needs reply</span>' : ''}<span>${(t.msgs?.length || 0)} message${(t.msgs?.length || 0) === 1 ? '' : 's'}</span></div></button>`;
    }).join('');
    $('rows').scrollTop = top;
  }

  function paintBanner() {
    $('banner').innerHTML = ui.errors.map(e => `<div class="banner">${esc(e)}</div>`).join('');
  }

  function paintStatus() {
    const s = $('status'), rf = $('rf');
    s.className = 'status';
    s.textContent = ui.busy ? 'Reading ' + ui.progress : state.lastRefresh ? 'Updated ' + ago(state.lastRefresh / 1e3) : '';
    rf.classList.toggle('spin', ui.busy); rf.disabled = ui.busy;
    rf.title = 'Refreshes by itself every 5 minutes, also while the tab is in the background, as long as a Nexus tab is open';
  }

  let titleTag = '';
  function paintBadge() {
    const n = allThreads().filter(needs).length;
    const b = $('badge'); b.textContent = n || ''; b.dataset.n = n;
    const base = document.title.startsWith(titleTag) ? document.title.slice(titleTag.length) : document.title; // the page may have set its own title since
    titleTag = n ? `(${n}) ` : '';
    if (document.title !== titleTag + base) document.title = titleTag + base;
  }
  function paintBell() {
    const b = $('bell'), on = notifying();
    b.hidden = !canNotify(); b.classList.toggle('on', on);
    b.title = !canNotify() ? '' : Notification.permission === 'denied' ? 'Notifications are blocked for this site in the browser'
      : on ? 'Desktop notifications are on: click to turn them off' : 'Click to get a desktop notification when a new message arrives';
  }

  const link = t => `${modUrl(t.mod)}?tab=${t.kind === 'bug' ? 'bugs' : 'posts'}${t.kind === 'post' ? '&comment_id=' + t.id : ''}`;

  // Edit buttons only on my own messages that Nexus lets me edit, and only while no edit is open
  const editBtn = m => !ui.edit && typeof m.raw === 'string' ? `<button class="medit" data-a="edit" data-m="${esc(m.id)}" title="Edit this message">${icon('edit')}Edit</button>` : '';

  function paintDetail() {
    const t = ui.sel && findThread(ui.sel), el = $('detail');
    const sig = t ? [t.key, t.last, t.msgs?.length, statusCode(t), bodies(t), needs(t), pinned(t), t.closed, ui.sending, ui.sendErr, ui.note, ui.edit?.id].join('|') : 'none';
    if (sig === ui.detailSig) return; // a background refresh must not wipe a half-written link or the scroll position
    ui.detailSig = sig; ask = null;
    const hadFocus = root.activeElement?.id === 'draft', caret = hadFocus ? root.activeElement.selectionStart : 0;
    if (!t) { el.innerHTML = `<div class="empty">${icon('post')}<div>Pick a thread on the left.</div></div>`; return; }
    const ed = ui.edit?.key === t.key ? ui.edit : null, draft = ed ? ed.text : ui.drafts[t.key] || '', len = lenOf(t, draft), final = t.kind === 'bug' && isFinal(t);
    const bugBar = t.kind === 'bug' ? `<select class="sel" data-a="status" title="Bug status">${STATUSES.map(([c, l]) => `<option value="${c}" ${statusCode(t) === c ? 'selected' : ''}>${esc(l)}</option>`).join('')}</select>
      <span class="flag mut">${esc(t.version)}</span><span class="flag mut">Priority: ${esc(t.priority)}</span>${t.private ? '<span class="flag mut">Private</span>' : ''}${t.closed ? '<span class="flag mut">Closed</span>' : ''}` : '';
    el.innerHTML = `<div class="dhead">${modChip(t.mod)}<h2>${esc(t.title)}</h2>
        <div class="acts">${bugBar}<span class="spacer"></span>
        <button class="btn ${pinned(t) ? 'on' : ''}" data-a="pin" title="${pinned(t) ? 'Remove from the Pinned tab' : 'Keep this thread in the Pinned tab'}">${icon('pin')}<span>${pinned(t) ? 'Unpin' : 'Pin'}</span></button>
        ${needs(t) ? `<button class="btn" data-a="done" title="Hide from Needs reply until there is new activity">${icon('check')}<span>Mark done</span></button>` : ''}
        <a class="btn" href="${esc(link(t))}" target="_blank" rel="noopener">${icon('ext')}<span>Open on Nexus</span></a></div></div>
      <div class="msgs" id="msgs">${(t.msgs || []).map(m => `<div class="msg ${m.mine ? 'mine' : ''} ${ed?.id === m.id ? 'editing' : ''}">
        ${m.avatar ? `<img class="av" src="${esc(m.avatar)}" alt="" referrerpolicy="no-referrer">` : `<div class="av ini" style="background:hsl(${nameHue(m.user)} 35% 26%)">${esc(m.user.slice(0, 1).toUpperCase())}</div>`}
        <div class="bub"><div class="who"><b>${esc(m.user)}</b>${m.mine ? '<span class="you">you</span>' : ''}<span title="${esc(full(m.time))}">${m.time ? ago(m.time) : ''}</span>${editBtn(m)}</div>
        <div class="body">${m.html}</div></div></div>`).join('')}</div>
      <div class="composer ${ed ? 'editing' : ''}">${ed ? `<div class="ebar">${icon('edit')}<span>Editing your message</span><span class="spacer"></span><button class="btn" data-a="canceledit">Cancel</button></div>` : ''}${TOOLBAR}<textarea id="draft" placeholder="${ed ? 'Edit your message…' : final ? 'This bug is closed out. Replying is still possible.' : t.kind === 'post' ? 'Reply to the thread…' : 'Reply to the bug report…'}">${esc(draft)}</textarea><div class="pvbox body" id="pv" hidden></div>
        <div class="crow"><span>${hint(len, !!ed)}</span><span class="err">${esc(ui.sendErr)}</span><span class="okmsg">${esc(ui.note)}</span><span class="spacer"></span>
        <button class="btn pri" data-a="send" ${blocked(t, draft) ? 'disabled' : ''}>${icon(ed ? 'check' : 'send')}<span>${ui.sending ? (ed ? 'Saving…' : 'Sending…') : ed ? 'Save changes' : 'Send reply'}</span></button></div></div>`;
    fit($('draft'));
    const ms = $('msgs'); if (ms) ms.scrollTop = ms.scrollHeight;
    if (ui.preview) showPreview();
    if (hadFocus) { const d = $('draft'); d.focus(); d.setSelectionRange(caret, caret); }
  }

  function paint() { paintStatus(); paintBadge(); paintBell(); paintBanner(); if (!ui.open) return; paintSide(); paintTabs(); paintRows(); paintDetail(); }

  // ---------- preview (the draft as the site will show it) ----------
  // Same tags as the site's editor (b i u s sup sub url img list quote code offtop color size font left center right
  // youtube table). The output is built from escaped text and arguments checked here, so it does not go through
  // sanitize(), which drops the style attributes that colour, size and alignment need. It is an approximation of
  // the site's own rendering. A YouTube video is shown as a link, since iframes are never mounted here.
  const BB_RE = /\[(\/?)(b|i|u|s|sup|sub|url|img|list|\*|quote|code|offtop|color|size|font|left|center|right|youtube|table|tr|td)(?:=([^\]\n]*)| ((?:width|height)=[^\]\n]*))?\]/gi;
  const BB_BLOCK = new Set(['list', '*', 'quote', 'code', 'left', 'center', 'right', 'table', 'tr']);
  const BB_SIZE = [.7, .85, 1, 1.2, 1.6, 2.1];
  function bbTree(src) {
    const root = { kids: [] }, stack = [root], add = n => stack[stack.length - 1].kids.push(n);
    let last = 0, m;
    BB_RE.lastIndex = 0;
    while ((m = BB_RE.exec(src))) {
      const [all, close, tag] = m, arg = m[3] ?? m[4], name = tag.toLowerCase();
      if (m.index > last) add(src.slice(last, m.index));
      last = BB_RE.lastIndex;
      if (close) {
        const i = stack.findLastIndex(n => n.tag === name);
        if (i > 0 && arg === undefined) stack.length = i; else add(all); // a closing tag nobody opened is just text
      } else if (name === '*') {
        const i = stack.findLastIndex(n => n.tag === 'list');
        if (i < 0) add(all); else { stack.length = i + 1; const li = { tag: '*', kids: [] }; add(li); stack.push(li); } // an item ends the one before it
      } else if (name === 'code') {
        const end = src.toLowerCase().indexOf('[/code]', last); // a code block is shown as typed
        add({ tag: 'code', kids: [src.slice(last, end < 0 ? src.length : end)] });
        last = BB_RE.lastIndex = end < 0 ? src.length : end + 7;
      } else { const n = { tag: name, arg, kids: [] }; add(n); stack.push(n); }
    }
    if (last < src.length) add(src.slice(last));
    return root;
  }
  const bbText = kids => kids.every(k => typeof k === 'string') ? kids.join('').trim() : ''; // the plain text inside a tag
  function bbHtml(kids, parent) {
    const pt = parent?.tag;
    return kids.map((n, i) => {
      if (typeof n !== 'string') return bbTag(n);
      let s = n; // the line break after a block tag is layout, not a blank line
      if ((i === 0 && BB_BLOCK.has(pt)) || BB_BLOCK.has(kids[i - 1]?.tag)) s = s.replace(/^\n/, '');
      if (i === kids.length - 1 && BB_BLOCK.has(pt)) s = s.replace(/\n$/, '');
      if ((pt === 'list' || pt === 'table' || pt === 'tr') && !s.trim()) return '';
      return esc(s).replace(/\n/g, '<br>');
    }).join('');
  }
  function bbTag(n) {
    const inner = () => bbHtml(n.kids, n), arg = (n.arg ?? '').trim(), text = bbText(n.kids), t = n.tag;
    const span = style => `<span style="${style}">${inner()}</span>`;
    switch (t) {
      case 'b': return `<strong>${inner()}</strong>`;
      case 'i': return `<em>${inner()}</em>`;
      case 'u': case 's': case 'sup': case 'sub': case 'table': case 'tr': case 'td': return `<${t}>${inner()}</${t}>`;
      case 'quote': return `<blockquote>${inner()}</blockquote>`;
      case 'code': { const c = n.kids[0].replace(/^\n|\n$/g, ''); return c.includes('\n') ? `<pre>${esc(c)}</pre>` : `<code>${esc(c)}</code>`; }
      case 'list': return arg === '1' ? `<ol>${inner()}</ol>` : `<ul>${inner()}</ul>`;
      case '*': return `<li>${inner()}</li>`;
      case 'left': case 'center': case 'right': return `<div style="text-align:${t}">${inner()}</div>`;
      case 'offtop': return span('font-size:10px;color:#ccc');
      case 'color': return /^(#[0-9a-f]{3,8}|[a-z]{3,20})$/i.test(arg) ? span('color:' + arg) : inner();
      case 'size': return /^[1-6]$/.test(arg) ? span(`font-size:${BB_SIZE[arg - 1]}em`) : inner();
      case 'font': return /^[\w ]{1,40}$/.test(arg) ? span(`font-family:'${arg}'`) : inner();
      case 'url': { const href = arg || text; return /^https?:\/\/[^\s"'<>]+$/i.test(href) ? `<a href="${esc(href)}" target="_blank" rel="noopener noreferrer">${inner()}</a>` : inner(); }
      case 'img': {
        const size = arg.match(/^width=(\d{1,4}),height=(\d{1,4})$/i);
        return /^https:\/\/[^\s"'<>]+$/i.test(text) ? `<img src="${esc(text)}"${size ? ` width="${size[1]}" height="${size[2]}"` : ''} loading="lazy" referrerpolicy="no-referrer" alt="">` : esc(`[img]${text}[/img]`);
      }
      case 'youtube': return /^[\w-]{6,20}$/.test(text) ? `<a class="yt" href="https://www.youtube.com/watch?v=${text}" target="_blank" rel="noopener noreferrer">▶ YouTube video ${text}</a>` : esc(`[youtube]${text}[/youtube]`);
      default: return inner();
    }
  }
  const previewHtml = src => bbHtml(bbTree(src).kids, null) || '<div class="hint">Nothing to preview yet.</div>';

  // Preview replaces the box in place (the draft, its undo history and the thread's scroll position stay as they are).
  function showPreview() {
    const ta = $('draft');
    if (!ta) return;
    const on = ui.preview, c = ta.closest('.composer'), b = c.querySelector('.pvbtn'), box = $('pv');
    closeAsk();
    c.classList.toggle('pv', on); ta.hidden = on; box.hidden = !on;
    box.innerHTML = on ? previewHtml(ta.value) : '';
    b.classList.toggle('on', on);
    b.innerHTML = on ? `${icon('edit')}<span>Edit</span>` : `${icon('eye')}<span>Preview</span>`;
    b.title = on ? 'Back to writing' : 'See how the message will look on the site';
    if (!on) fit(ta);
  }

  // The reply box grows with what is typed (up to 40% of the window, then it scrolls), and never gets shorter than
  // the height it was dragged to (ui.draftH, which may be taller than that: the corner drags up to 70%). The thread
  // stays pinned to its last message while the box grows.
  function fit(ta) {
    if (!ta || ta.hidden) return;
    const ms = $('msgs'), pin = ms && ms.scrollHeight - ms.scrollTop - ms.clientHeight < 8;
    ta.style.height = 'auto';
    ta.style.height = Math.max(Math.min(ta.scrollHeight + ta.offsetHeight - ta.clientHeight, Math.round(innerHeight * .4)), ui.draftH) + 'px';
    ta.dataset.fit = ta.offsetHeight;
    if (pin) ms.scrollTop = ms.scrollHeight;
  }

  // ---------- formatting (BBCode written into the draft) ----------
  function splice(ta, from, to, text, c1, c2 = c1) {
    ta.focus(); ta.setSelectionRange(from, to);
    // insertText keeps Ctrl+Z working; setRangeText is the fallback
    if (!(typeof document.execCommand === 'function' && document.execCommand('insertText', false, text))) {
      ta.setRangeText(text, from, to, 'end'); ta.dispatchEvent(new Event('input', { bubbles: true }));
    }
    ta.setSelectionRange(from + c1, from + c2);
  }
  const CLEAR = /\[\/?(?:b|i|u|s|sup|sub)\]|\[\/?(?:color|size|font)(?:=[^\]]*)?\]/gi;
  const ASK = {
    img: ['Direct image link (.jpg .png .gif)', u => /^https?:\/\/.+\.(jpg|jpeg|png|gif)$/i.test(u) && `[img]${u}[/img]`, 'Needs a direct image link ending in .jpg, .png or .gif'],
    video: ['YouTube link', u => { const m = u.match(/^https?:\/\/youtu\.be\/([\w-]+)/i) || u.match(/^https?:\/\/(?:www\.)?youtube\.com\/watch\?(?:.*&)?v=([\w-]+)/i); return m && `[youtube]${m[1]}[/youtube]`; }, 'Paste a YouTube link (youtube.com/watch?v=… or youtu.be/…)'],
    link: ['Link address (https://…)', (u, sel) => /^https?:\/\/\S+$/i.test(u) && (sel ? `[url=${u}]${sel}[/url]` : `[url]${u}[/url]`), 'Needs a link starting with http:// or https://'],
  };
  let ask = null;
  function closeAsk() { ask = null; const a = $('ask'); if (a) a.hidden = true; }
  function format(kind, arg) {
    const ta = $('draft');
    if (!ta) return;
    const a = ta.selectionStart, b = ta.selectionEnd, sel = ta.value.slice(a, b);
    const wrap = (o, c) => splice(ta, a, b, o + sel + c, o.length, o.length + sel.length);
    if (WRAP[kind]) wrap(`[${WRAP[kind]}]`, `[/${WRAP[kind]}]`);
    else if (kind === 'color') wrap(`[color=${arg}]`, '[/color]');
    else if (kind === 'size') wrap(`[size=${arg}]`, '[/size]');
    else if (kind === 'font') wrap(`[font=${arg}]`, '[/font]');
    else if (kind === 'ul' || kind === 'ol') {
      const o = kind === 'ul' ? '[list]' : '[list=1]', items = sel.split('\n').map(l => l.trim()).filter(Boolean).map(l => '[*]' + l);
      const body = o + '\n' + (items.length ? items.join('\n') : '[*]') + '\n[/list]';
      splice(ta, a, b, body, items.length ? body.length : o.length + 4);
    } else if (kind === 'clear') {
      const all = a === b, text = all ? ta.value : sel, out = text.replace(CLEAR, '');
      splice(ta, all ? 0 : a, all ? ta.value.length : b, out, out.length);
    } else if (ASK[kind]) {
      ask = { kind, a, b, sel };
      const box = $('ask'), inp = $('askin');
      box.hidden = false; $('askerr').textContent = ''; inp.value = ''; inp.placeholder = ASK[kind][0]; inp.focus();
    }
  }
  function submitAsk() {
    if (!ask) return;
    const [, make, err] = ASK[ask.kind], text = make($('askin').value.trim(), ask.sel);
    if (!text) { $('askerr').textContent = err; return; }
    const ta = $('draft'), { a, b, kind } = ask;
    closeAsk();
    // a link wraps the selected text; an image or video goes in after it
    if (kind === 'link') splice(ta, a, b, text, text.length); else splice(ta, b, b, text, text.length);
  }

  // ---------- events ----------
  function open() {
    ui.open = true; $('ov').classList.add('on');
    if (ui.view === 'needs' && !allThreads().some(needs)) ui.view = 'all';
    paint();
    if (!ui.busy && Date.now() - state.lastRefresh > AUTO_MS) refreshAll(true);
  }
  const close = () => { ui.open = false; $('ov').classList.remove('on'); };

  function startEdit(id) {
    const t = findThread(ui.sel), m = t?.msgs?.find(x => x.id === id);
    if (!m || typeof m.raw !== 'string' || ui.sending || ui.edit) return;
    ui.edit = { key: t.key, id, text: m.raw, orig: m.raw }; ui.preview = false; ui.sendErr = ''; ui.note = '';
    paintDetail();
    const d = $('draft'); d.focus(); d.setSelectionRange(d.value.length, d.value.length);
    root.querySelector('.msg.editing')?.scrollIntoView?.({ block: 'nearest' });
  }
  function cancelEdit() { if (ui.sending) return; ui.edit = null; ui.preview = false; ui.sendErr = ''; ui.note = ''; paintDetail(); $('draft')?.focus(); }

  // Opening a bug thread reads it again: an edit made on the site changes nothing the bug list shows.
  async function reread(t) {
    try {
      const rep = parseReplies(await repliesReq(t.id)), cur = findThread(t.key);
      if (cur) { applyReplies(cur, rep); state.ack[cur.key] = cur.last; save(); paint(); }
    } catch { /* the copy we have stays */ }
  }

  function select(key) {
    if (ui.edit && ui.edit.key !== key) ui.edit = null; // an edit belongs to its thread
    if (key !== ui.sel) ui.preview = false; // the same thread clicked again repaints nothing, so it keeps its mode
    ui.sel = key; ui.sendErr = ''; ui.note = '';
    const t = findThread(key);
    if (t) { state.ack[key] = t.last; save(); }
    $('ui').classList.add('det'); paint();
    if (t?.kind === 'bug') reread(t);
  }

  async function doSend() {
    const t = findThread(ui.sel), ed = ui.edit, text = (ed ? ed.text : ui.drafts[ui.sel] || '').trim();
    if (!t || blocked(t, text)) return;
    const m = ed && t.msgs.find(x => x.id === ed.id);
    if (ed && !m) { ui.sendErr = 'That message is no longer in the thread: Refresh and try again.'; paintDetail(); return; }
    ui.sending = true; ui.sendErr = ''; ui.note = ''; paintDetail();
    try { if (ed) { await editMessage(t, m, text); ui.edit = null; ui.preview = false; ui.note = ui.sendErr ? '' : 'Saved on Nexus.'; } else { await send(t, text); delete ui.drafts[t.key]; ui.preview = false; ui.note = 'Sent on Nexus.'; } }
    catch (e) { ui.sendErr = e.cloudflare ? 'Cloudflare wants a browser check: open a Nexus page first.' : e.message; }
    finally { ui.sending = false; save(); paint(); }
  }

  root.addEventListener('click', async e => {
    const el = e.target.closest('[data-a]');
    const sw = root.querySelector('.swatches');
    if (sw && !(el && el.dataset.a === 'colors')) sw.hidden = true;
    if (!el) return;
    const a = el.dataset.a;
    if (a === 'open') open();
    else if (a === 'fmt') format(el.dataset.f);
    else if (a === 'preview') { ui.preview = !ui.preview; showPreview(); if (!ui.preview) $('draft').focus(); }
    else if (a === 'colors') sw.hidden = !sw.hidden;
    else if (a === 'color') format('color', el.dataset.c);
    else if (a === 'askok') submitAsk();
    else if (a === 'askno') { closeAsk(); $('draft').focus(); }
    else if (a === 'close') close();
    else if (a === 'refresh') refreshAll(true);
    else if (a === 'bell') toggleBell();
    else if (a === 'manage') { ui.manage = !ui.manage; paint(); }
    else if (a === 'addmod') addMod();
    else if (a === 'remove') removeMod(+el.dataset.id);
    else if (a === 'mod') { ui.mod = el.dataset.id; paint(); }
    else if (a === 'view') { ui.view = el.dataset.v; paint(); }
    else if (a === 'sel') select(el.dataset.k);
    else if (a === 'send') doSend();
    else if (a === 'edit') startEdit(el.dataset.m);
    else if (a === 'canceledit') cancelEdit();
    else if (a === 'done') { const t = findThread(ui.sel); if (t) { state.done[t.key] = t.last; save(); paint(); } }
    else if (a === 'pin') { const t = findThread(ui.sel); if (t) { if (pinned(t)) delete state.pins[t.key]; else state.pins[t.key] = Date.now(); save(); paint(); } }
    else if (a === 'readall') { for (const t of allThreads()) state.ack[t.key] = t.last; save(); paint(); }
  });
  root.addEventListener('change', async e => {
    const sa = e.target.dataset.a;
    if (sa === 'rename') { renameMod(e.target); return; }
    if (sa === 'size' || sa === 'font') { const v = e.target.value; e.target.value = ''; if (v) format(sa, v); return; }
    if (sa !== 'status') return;
    const t = findThread(ui.sel);
    if (!t) return;
    try { await setStatus(t, +e.target.value); ui.sendErr = ''; }
    catch (err) { ui.sendErr = 'Status not changed: ' + err.message; }
    save(); paint();
  });
  root.addEventListener('mousedown', e => { if (e.target.closest('.tb > button, .sw')) e.preventDefault(); });
  root.addEventListener('input', e => {
    if (e.target.id === 'q') { ui.q = e.target.value; paintRows(); }
    else if (e.target.id === 'draft') {
      if (ui.edit) ui.edit.text = e.target.value; else ui.drafts[ui.sel] = e.target.value;
      const t = findThread(ui.sel), len = lenOf(t, e.target.value), b = root.querySelector('[data-a="send"]');
      b.disabled = blocked(t, e.target.value);
      root.querySelector('.crow span').textContent = hint(len, !!ui.edit);
      fit(e.target);
    }
  });
  // dragging the corner of the reply box sets the height it keeps (the release can happen anywhere on the page)
  window.addEventListener('pointerup', () => {
    const ta = $('draft');
    if (ta && !ta.hidden && Math.abs(ta.offsetHeight - (+ta.dataset.fit || 0)) > 2) ui.draftH = ta.offsetHeight;
  });
  root.addEventListener('keydown', e => {
    if (e.key === 'Enter' && (e.ctrlKey || e.metaKey) && e.target.id === 'draft') { e.preventDefault(); doSend(); }
    else if ((e.ctrlKey || e.metaKey) && e.target.id === 'draft' && ['b', 'i', 'u'].includes(e.key.toLowerCase())) { e.preventDefault(); format(e.key.toLowerCase()); }
    else if (e.key === 'Escape' && e.target.id === 'draft' && ui.edit) cancelEdit();
    else if ((e.target.id === 'addid' || e.target.id === 'addname') && e.key === 'Enter') { e.preventDefault(); addMod(); }
    else if (e.target.id === 'askin' && e.key === 'Enter') { e.preventDefault(); submitAsk(); }
    else if (e.target.id === 'askin' && e.key === 'Escape') { closeAsk(); $('draft').focus(); }
  });
  document.addEventListener('keydown', e => {
    if (e.key === 'Escape' && ui.open && !root.activeElement?.matches('textarea,input')) close();
  });

  // ---------- start ----------
  (document.body || document.documentElement).appendChild(host);
  paint();
  if (location.hash === '#wd-inbox') open();

  // What is already in the inbox when this version first runs is not news.
  if (!state.notified) { state.notified = Object.fromEntries(allThreads().map(t => [t.key, t.last])); save(); }

  // Auto refresh: every AUTO_MS in any open Nexus tab, visible or not, only one tab at a time (shared lock + last
  // refresh in localStorage), and not for 30 minutes after an error. A tab in the background waits 45 s longer, so
  // the one in front (where the open thread should be current) goes first.
  function due() {
    const s = stored();
    return !ui.busy && (s.lock || 0) < Date.now() && Date.now() > (s.pauseUntil || 0)
      && Date.now() - Math.max(state.lastRefresh, s.lastRefresh || 0) > AUTO_MS + (document.hidden ? 45e3 : 0);
  }
  const auto = () => { if (due()) refreshAll(); };
  setTimeout(auto, 3000);
  setInterval(() => { auto(); paintBadge(); if (ui.open && !ui.busy) paintStatus(); }, 30e3);
  document.addEventListener('visibilitychange', auto);
  // another tab refreshed or read something: take over its state instead of overwriting it later
  window.addEventListener('storage', e => {
    if (e.key !== KEY || ui.busy) return;
    Object.assign(state, stored()); paint();
  });
})();
