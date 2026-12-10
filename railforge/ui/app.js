/* RailForge Pro — UI controller */
'use strict';

var $ = function (id) { return document.getElementById(id); };
var el = {
  tabBar: $('tab-bar'), mainPanel: $('main-panel'), licenseView: $('view-license'),
  genView: $('view-tab-gen'), memView: $('view-tab-mem'), accView: $('view-tab-acc'),
  badge: $('license-badge'), generateBtn: $('btn-generate'), prepareBtn: $('btn-prepare'),
  verChip: $('ver-chip'), updVer: $('upd-ver')
};

var STATE = {
  unit: 'auto', resolved: 'mm', compInfo: null, pathStats: null,
  last: null, presets: {}, recents: [], updater: { repo: '', auto: true }, ui: {},
  warehouse: false, busy: false
};

/* ------------------------------------------------------------------ boot */
document.addEventListener('DOMContentLoaded', function () {
  bindTabs(); bindActions(); bindKeys();
  try { sketchup.ready(); } catch (e) { /* preview mode */ }
});

function call(fn, args) {
  try { return window.sketchup ? window.sketchup[fn].apply(window.sketchup, args || []) : null; }
  catch (e) { return null; }
}

/* key handling: Enter = activate / generate */
document.addEventListener('keydown', function (ev) {
  if (ev.key !== 'Enter' || ev.target.tagName === 'TEXTAREA') return;
  if (el.licenseView.style.display !== 'none') { activateLicense(); return; }
  if (visible(el.genView) && !STATE.busy) generateRailing();
});

/* ------------------------------------------------------------------ tabs */
function bindTabs() {
  var btns = document.querySelectorAll('.tab-btn');
  btns.forEach(function (b) {
    b.addEventListener('click', function () { showTab(b.dataset.tab); });
  });
}

function showTab(name) {
  document.querySelectorAll('.tab-btn').forEach(function (b) {
    b.classList.toggle('active', b.dataset.tab === name);
  });
  el.genView.style.display = name === 'gen' ? 'flex' : 'none';
  el.memView.style.display = name === 'mem' ? 'flex' : 'none';
  el.accView.style.display = name === 'acc' ? 'flex' : 'none';
  updateFooterButtons();
  call('ui_tab', [name]);
  if (name === 'acc') armUpdatePoller(true);
  else armUpdatePoller(false);
}

function updateFooterButtons() {
  var onGen = visible(el.genView);
  el.generateBtn.style.display = onGen ? 'flex' : 'none';
  el.prepareBtn.style.display = onGen ? 'flex' : 'none';
}

function visible(node) { return node && node.style.display !== 'none'; }

/* ------------------------------------------------------------------ ruby pushes */
function setVersion(payload) {
  el.verChip.textContent = 'v' + payload.version;
  el.updVer.textContent = 'v' + payload.version;
  if (payload.name) $('brand-name').textContent = payload.name;
}

function setEdition(payload) {
  STATE.warehouse = !!(payload && payload.warehouse);
  var card = $('card-updates');
  if (card) card.style.display = STATE.warehouse ? 'none' : '';
}

function setHardwareId(val) { var d = $('machine-code-display'); if (d) d.value = val; }
function setActivationUrl(url) { STATE.activationUrl = url; }

function setAutoUnits(payload) {
  STATE.unit = payload.unit || 'auto';
  STATE.resolved = payload.resolved || 'mm';
  var sel = $('unit-selector');
  if (sel) sel.value = 'auto';
  var label = $('unit-label');
  refreshUnitDependentLabels();
}

function setMemoryState(payload) {
  STATE.last = payload.last || {};
  STATE.presets = payload.presets || {};
  STATE.recents = payload.recents || [];
  STATE.updater = payload.updater || STATE.updater;
  STATE.ui = payload.ui || {};
  renderPresets(); renderRecents(); renderRemember(); applyLast(); renderLastSaved();
  if (STATE.updater.auto !== undefined) $('upd-auto').checked = STATE.updater.auto !== false;
  /* one silent background update check per dialog session (auto mode on) */
  if (!STATE._autoChecked) {
    STATE._autoChecked = true;
    if (!STATE.warehouse && STATE.updater.auto !== false) setTimeout(function () { updaterStart(true); }, 900);
  }
}

function renderRemember() {
  $('remember-toggle').checked = STATE.ui.remember !== false;
}

function renderLastSaved() {
  var p = $('last-saved');
  if (STATE.last && STATE.last.savedAt) {
    var t = new Date(STATE.last.savedAt * 1000);
    p.textContent = 'Last: ' + pad(t.getHours()) + ':' + pad(t.getMinutes()) + ' · ' +
      (STATE.last.unit || 'auto') + ' · h=' + (STATE.last.heightRaw || '—') +
      ' · ' + (STATE.last.endBehavior || 'trim');
  } else {
    p.textContent = 'Nothing remembered yet.';
  }
}

function pad(n) { return (n < 10 ? '0' : '') + n; }

function applyLast() {
  if (STATE.ui.remember !== false && STATE.last) {
    var L = STATE.last;
    if (L.unit) $('unit-selector').value = L.unit;
    if (L.heightRaw) $('rail-height').value = L.heightRaw;
    if (L.endBehavior) $('end-behavior').value = L.endBehavior;
    if (L.lockAspect !== undefined) $('lock-aspect').checked = L.lockAspect !== false;
    if (L.bendMode) { $('bend-mode').value = L.bendMode; toggleBendCustom(); }
    if (L.bendRaw) $('bend-raw').value = L.bendRaw;
    if (L.cornerAngleDeg) $('corner-angle').value = L.cornerAngleDeg;
    if (L.weldCorners !== undefined) $('weld-corners').checked = L.weldCorners !== false;
    if (L.postMode) $('post-plumb').checked = L.postMode !== 'perp';
    if (L.twistDeg !== undefined) $('twist-deg').value = L.twistDeg;
    if (L.lateralRaw !== undefined) $('lateral-off').value = L.lateralRaw || 0;
    if (L.verticalRaw !== undefined) $('vertical-off').value = L.verticalRaw || 0;
    if (L.compPath) { $('comp-path').value = L.compPath; call('comp_info', [L.compPath]); }
  }
  refreshUnitDependentLabels();
}

function setLicenseStatus(s) {
  var locked = !s.valid;
  el.tabBar.style.display = locked ? 'none' : 'flex';
  el.mainPanel.style.display = locked ? 'none' : 'flex';
  el.licenseView.style.display = locked ? 'flex' : 'none';
  document.querySelectorAll('.hide-when-locked').forEach(function (b) { b.hidden = locked; });

  var actBtn = $('btn-activate');
  if (actBtn.disabled) { actBtn.disabled = false; actBtn.querySelector('span').textContent = 'Activate License'; }

  if (locked) {
    el.badge.textContent = 'Unlicensed';
    el.badge.classList.remove('ok');
    $('gate-title').textContent = s.error ? 'Activation Failed' : 'Activation Required';
    $('gate-desc').textContent = s.error || 'Activate with your email and license key to unlock the engine.';
    $('gate-desc').style.color = s.error ? 'var(--err)' : 'var(--text-2)';
    var ic = document.querySelector('.gate-icon use');
    if (s.error && ic) ic.setAttribute('href', '#i-x');
  } else {
    $('lic-user').textContent = s.user || '—';
    $('lic-type').textContent = (s.type || 'license').toUpperCase();
    $('lic-act').textContent = s.activated || '—';
    $('lic-exp').textContent = s.expires || 'Permanent';
    el.badge.textContent = (s.user || 'Licensed') + ' · active';
    el.badge.classList.add('ok');
    showTab('gen');
  }
}

function setComponentPath(path) { $('comp-path').value = path; }
function setUpdaterConfig(cfg) {
  STATE.updater = cfg || STATE.updater;
  if (STATE.updater.auto !== undefined) $('upd-auto').checked = STATE.updater.auto !== false;
}
function setUpdaterState(snap) { renderUpdaterState(snap); }

/* ------------------------------------------------------------------ unit section */
$('unit-selector') && $('unit-selector').addEventListener('change', function () {
  refreshUnitDependentLabels();
  $('rail-height').placeholder = $heightPlaceholder(currentUnit());
  saveUi();
});

function currentUnit() { return $('unit-selector').value || 'auto'; }
function effUnit() { return currentUnit() === 'auto' ? STATE.resolved : currentUnit(); }

function $heightPlaceholder(u) {
  return { mm: '900', cm: '90', m: '0.9', in: '36', ft: "3.0'", ftin: "3'-6\"" }[u] || '900';
}

function refreshUnitDependentLabels() {
  $('rail-height').placeholder = $heightPlaceholder(effUnit());
  renderPathStats(STATE.pathStats);
  renderCompInfo(STATE.compInfo);
}

/* JS mirror of RailForge::Core::Units (display-only; Ruby re-parses exactly) */
function parseInches(raw, unit) {
  var s = String(raw == null ? '' : raw).trim().replace(/[’″]/g, function (c) { return c === '’' ? "'" : '"'; });
  if (!s) return NaN;
  var m;
  if ((m = s.match(/^(-?[\d.,]+)\s*(mm|cm|m|ft|in)\s*$/i))) {
    var v = dec(m[1]); if (isNaN(v)) return NaN;
    switch (m[2].toLowerCase()) {
      case 'mm': return v / 25.4; case 'cm': return v / 2.54;
      case 'm': return v / 0.0254; case 'ft': return v * 12; default: return v;
    }
  }
  if ((m = s.match(/^(-?[\d.,]+)\s*'\s*-?\s*([\d.,\s/"]*)$/))) {
    var ft = dec(m[1]), inch = fracVal(m[2]);
    if (isNaN(ft) || inch === null) return NaN;
    return ft * 12 + inch;
  }
  if ((m = s.match(/^(-?[\d.,]+)\s*'$/))) { var f = dec(m[1]); return isNaN(f) ? NaN : f * 12; }
  var n = fracVal(s);
  if (n === null) return NaN;
  switch (unit) {
    case 'mm': return n / 25.4; case 'cm': return n / 2.54;
    case 'm': return n / 0.0254; case 'ft': return n * 12; default: return n;
  }
}
function dec(str) { str = str.trim().replace(/^(-?)\./, '$10.'); var c = str.match(/,/); if (c && !/\.\d/.test(str)) str = str.replace(/,/g, '.'); else str = str.replace(/,/g, ''); var v = parseFloat(str); return isNaN(v) ? NaN : v; }
function fracVal(str) {
  str = String(str == null ? '' : str).replace(/"/g, '').trim();
  if (!str) return 0;
  if (/,(\d{1,2})$/.test(str)) str = str.replace(/,/g, '.');
  var m = str.match(/^(-?)\s*(\d+(?:\.\d+)?)?\s*(\d+)\s*\/\s*(\d+)$/);
  if (m) { var d = parseFloat(m[4]); if (!d) return null; var v = (m[2] ? parseFloat(m[2]) : 0) + parseInt(m[3], 10) / d; return m[1] === '-' ? -v : v; }
  if (/^-?\d+(?:\.\d+)?$/.test(str.replace(/,/g, '.'))) return parseFloat(str.replace(/,/g, '.'));
  return null;
}
function fmtInches(inches, unit) {
  if (isNaN(inches)) return '—';
  switch (unit) {
    case 'mm': return round(inches * 25.4, 1) + ' mm';
    case 'cm': return round(inches * 2.54, 1) + ' cm';
    case 'm': return round(inches / 0.0254, 3) + ' m';
    case 'ft': return round(inches / 12, 3) + ' ft';
    case 'ftin': return fmtFtIn(inches);
    default: return round(inches, 2) + ' in';
  }
}
function round(v, dp) { var f = Math.pow(10, dp); return +(Math.round(v * f) / f).toFixed(dp); }
function fmtFtIn(v) {
  if (v === undefined || v === null || isNaN(v)) return '—';
  var neg = v < 0; v = Math.abs(v);
  var ft = Math.floor(v / 12), rem = v - ft * 12;
  var six = Math.round(rem * 16);
  if (six >= 192) { ft += 1; six -= 192; }
  var whole = Math.floor(six / 16), frac = six % 16;
  var g = function gcd(a, b) { return b ? g(b, a % b) : a; }, d = frac ? 16 / g(frac, 16) : 1, n = frac ? frac / g(frac, 16) : 0;
  var txt = n ? (whole ? whole + ' ' : '') + n + '/' + d : String(whole);
  return (neg ? '-' : '') + ft + "'-" + txt + '"';
}

/* ------------------------------------------------------------------ path detection */
function refreshDetection() {
  $('path-hint').textContent = 'Tracing selection…';
  call('detect_selection', []);
}

/* Ruby pushes the parsed path stats (HtmlDialog callbacks cannot return). */
function setPathStats(s) { renderPathStats(s); }

function renderPathStats(s) {
  var card = $('path-stats');
  if (!s || !s.ok) {
    if (s && s.message) toast(s.message, 'err');
    card.classList.add('empty');
    $('st-edges').textContent = '–'; $('st-paths').textContent = '–';
    $('st-length').textContent = '–'; $('st-shape').textContent = '–';
    $('path-hint').textContent = s && s.message ? s.message : 'Select connected edges in the model, then press Detect.';
    STATE.pathStats = null;
    return;
  }
  STATE.pathStats = s;
  card.classList.remove('empty');
  $('st-edges').textContent = s.edges;
  $('st-paths').textContent = s.paths;
  $('st-length').textContent = fmtInches(s.totalIn, currentUnit() === 'auto' ? STATE.resolved : currentUnit());
  $('st-shape').textContent = s.loops > 0 ? 'Closed loop' + (s.loops > 1 ? 's' : '') : 'Open run' + (s.paths > 1 ? 's' : '');
  $('path-hint').textContent = 'Path locked. Corner blends will be welded automatically.';
  renderCompInfo(STATE.compInfo);
}

/* ------------------------------------------------------------------ component */
function bindActions() {
  $('btn-detect').addEventListener('click', refreshDetection);
  $('btn-browse').addEventListener('click', function () { call('browse_component'); });
  $('btn-clear-recents').addEventListener('click', function () { call('clear_recents'); });
  $('btn-clear-recents-2').addEventListener('click', function () { call('clear_recents'); });
  $('recents').addEventListener('change', function () {
    var p = $('recents').value;
    if (p) { $('comp-path').value = p; call('comp_info', [p]); }
  });
  $('rail-height').addEventListener('input', function () { renderCompInfo(STATE.compInfo); });
  $('lock-aspect').addEventListener('change', function () { renderCompInfo(STATE.compInfo); });
  $('bend-mode').addEventListener('change', toggleBendCustom);
  $('btn-activate').addEventListener('click', activateLicense);
  $('btn-copy-hwid').addEventListener('click', function () {
    copyText($('machine-code-display').value); toast('Machine code copied', 'ok');
  });
  $('btn-generate').addEventListener('click', generateRailing);
  $('btn-prepare').addEventListener('click', function () { call('prepare_component'); });
  $('btn-deactivate').addEventListener('click', function () {
    confirmBox('Deactivate license', 'Remove the stored license key from this PC? You will need to re-activate.', function () {
      call('deactivate_license'); toast('License disabled on this PC');
    });
  });
  $('remember-toggle').addEventListener('change', function () {
    saveUi(function () { toast($('remember-toggle').checked ? 'Memory on' : 'Memory off'); });
  });
  $('btn-save-preset').addEventListener('click', savePreset);
  $('btn-upd-check').addEventListener('click', function () { updaterStart(false); });
  $('btn-upd-download').addEventListener('click', function () { starterDownload(); });
  $('btn-upd-install').addEventListener('click', function () {
    call('updater_install', []);
  });
  $('btn-open-log').addEventListener('click', function () { call('open_log'); });
  $('btn-release-notes').addEventListener('click', function () {
    if (STATE._latest && STATE._latest.page) call('open_release_page', [STATE._latest.page]);
  });
  $('modal-yes').addEventListener('click', function () { var f = uiModYes; closeModal(); f && f(); });
  $('modal-no').addEventListener('click', closeModal);
  /* toast zone */
  var tz = document.createElement('div'); tz.id = 'toast-zone'; document.body.appendChild(tz);
}

function toggleBendCustom() {
  var custom = $('bend-mode').value === 'custom';
  $('bend-raw').style.display = custom ? 'block' : 'none';
}

function setComponentInfo(info) { renderCompInfo(info); }

function renderCompInfo(info) {
  STATE.compInfo = (info && info.ok) ? info : STATE.compInfo;
  var chip = $('comp-info');
  if (!STATE.compInfo) { chip.style.display = 'none'; return; }
  chip.style.display = 'flex';
  var u = effUnit();
  var w = STATE.compInfo.longAxisY ? STATE.compInfo.h : STATE.compInfo.w;
  var h = STATE.compInfo.d;
  $('ci-size').textContent = 'module ' + fmtInches(w, u).replace(/\s/g, '') + ' × ' + fmtInches(h, u).replace(/\s/g, '');
  var est = '—';
  if (STATE.pathStats && STATE.pathStats.ok && w > 0) {
    var total = STATE.pathStats.totalIn;
    var hs = parseInches($('rail-height').value, effUnit()) || 0;
    var scale = $('lock-aspect').checked && h > 0 ? Math.max(0.01, hs / h) : 1;
    var task = $('end-behavior').value === 'distribute' ? Math.round(total / (w * scale)) : Math.ceil(total / (w * scale));
    est = '≈ ' + Math.max(1, task) + ' modules';
  }
  $('ci-mods').textContent = est;
}

function renderPresets() {
  var list = $('preset-list'); list.innerHTML = '';
  var keys = Object.keys(STATE.presets);
  $('preset-count').textContent = keys.length;
  keys.sort(function (a, b) { return a.localeCompare(b); });
  keys.forEach(function (k) {
    var row = document.createElement('div'); row.className = 'list-item';
    row.innerHTML = '<svg style="width:13px;height:13px;color:var(--accent)"><use href="#i-bookmark"/></svg>' +
      '<span class="name"></span>' +
      '<button class="btn-ghost" data-a="load">Load</button>' +
      '<button class="btn-ghost sq" data-a="del" title="Delete"><svg style="width:12px;height:12px"><use href="#i-trash"/></svg></button>';
    row.querySelector('.name').textContent = k;
    row.querySelector('[data-a="load"]').addEventListener('click', function () { applyPreset(k); });
    row.querySelector('[data-a="del"]').addEventListener('click', function () {
      confirmBox('Delete preset', 'Delete "' + k + '" permanently?', function () {
        call('delete_preset', [k]); toast('Preset deleted');
      });
    });
    list.appendChild(row);
  });
}

function applyPreset(name) {
  var p = STATE.presets[name];
  if (!p) return;
  var L = JSON.parse(JSON.stringify(p));
  STATE.last = Object.assign({}, STATE.last, L);
  applyLast();
  renderCompInfo(STATE.compInfo);
  toast('Preset "' + name + '" loaded', 'ok'); showTab('gen');
}

function savePreset() {
  var name = $('preset-name').value.trim();
  if (!name) { toast('Enter a preset name first', 'err'); return; }
  call('save_preset', [name, JSON.stringify(collectSettings(false))]);
}
function onPresetSaved(r) {
  if (!r) return;
  toast(r.message || (r.ok ? 'Preset saved' : 'Save failed'), r.ok ? 'ok' : 'err');
  if (r.ok) $('preset-name').value = '';
}

function renderRecents() {
  var sel = $('recents');
  sel.innerHTML = '<option value="">Recent components…</option>';
  STATE.recents.forEach(function (p) {
    var o = document.createElement('option'); o.value = p;
    o.textContent = p.split(/[\/\\]/).pop() + ' — ' + p;
    sel.appendChild(o);
  });
  $('recents-row').style.display = STATE.recents.length ? 'flex' : 'none';
  var list = $('recent-list'); list.innerHTML = '';
  STATE.recents.forEach(function (p) {
    var row = document.createElement('div'); row.className = 'list-item';
    row.innerHTML = '<span class="name"></span>';
    row.querySelector('.name').textContent = p; row.title = p;
    row.addEventListener('click', function () {
      $('comp-path').value = p; call('comp_info', [p]); showTab('gen');
    });
    list.appendChild(row);
  });
}

function saveUi(extra) {
  var payload = { tab: activeTab(), remember: $('remember-toggle').checked };
  if (extra && typeof extra === 'object') Object.assign(payload, extra);
  call('set_ui', [JSON.stringify(payload)]);
  if (typeof extra === 'function') extra();
}
function activeTab() {
  var b = document.querySelector('.tab-btn.active'); return b ? b.dataset.tab : 'gen';
}

/* ------------------------------------------------------------------ generate */
function collectSettings(withPaths) {
  var bendMode = $('bend-mode').value;
  var data = {
    unit: currentUnit(),
    heightRaw: $('rail-height').value.trim(),
    endBehavior: $('end-behavior').value,
    lockAspect: $('lock-aspect').checked,
    bendMode: bendMode,
    bendRaw: bendMode === 'custom' ? $('bend-raw').value.trim() : '',
    cornerAngleDeg: parseFloat($('corner-angle').value) || 30,
    weldCorners: $('weld-corners').checked,
    postMode: $('post-plumb').checked ? 'plumb' : 'perp',
    twistDeg: parseFloat($('twist-deg').value) || 0,
    lateralRaw: $('lateral-off').value.trim(),
    verticalRaw: $('vertical-off').value.trim()
  };
  if (withPaths !== false) data.compPath = $('comp-path').value.trim();
  return data;
}

function generateRailing() {
  var cp = $('comp-path').value.trim();
  if (!cp) { toast('Select a railing component (.skp) first', 'err'); return; }
  var dims = parseInches($('rail-height').value, effUnit());
  if (isNaN(dims) || dims <= 0) { toast('Height is not a valid measurement', 'err'); return; }

  setBusy(true);
  markLog('Generating…');
  var data = collectSettings(true);
  call('generate_railing', [data]);
  /* watchdog: Ruby always pushes onGenerated; this only guards a crashed engine */
  clearTimeout(STATE._genTimer);
  STATE._genTimer = setTimeout(function () {
    if (STATE.busy) { setBusy(false); toast('Generation timed out — see debug log', 'err'); }
  }, 300000);
}

function onGenerated(r) {
  clearTimeout(STATE._genTimer);
  setBusy(false);
  if (r && r.ok) {
    markLog('✓ ' + r.message + ' — corners welded: ' + r.corners);
    $('engine-dot').className = 'dot ok';
    toast('Railing generated', 'ok');
    setTimeout(refreshDetection, 250);
  } else {
    markLog('× ' + ((r && r.error) || 'Generation failed'));
    $('engine-dot').className = 'dot err';
    toast((r && r.error) || 'Generation failed — see debug log', 'err');
  }
}

function setBusy(v) {
  STATE.busy = v;
  el.generateBtn.disabled = v;
  el.generateBtn.querySelector('span').textContent = v ? 'Forging…' : 'Generate Railing';
}
function markLog(txt) { $('log-line').textContent = txt; }
function rfProgress(p) {
  $('bar-fill').style.width = Math.max(0, Math.min(100, p.pct || 0)) + '%';
  if (p.msg) markLog(p.pct >= 100 ? 'Done.' : p.msg);
  if (p.pct >= 100) setTimeout(function () { $('bar-fill').style.width = '0%'; }, 900);
}

/* ------------------------------------------------------------------ license */
function activateLicense() {
  var email = $('activation-email').value.trim();
  var key = $('license-key-input').value.trim();
  if (!email) { toast('Enter your activation email', 'err'); return; }
  if (!key) { toast('Paste your license key', 'err'); return; }

  var btn = $('btn-activate');
  btn.disabled = true; btn.querySelector('span').textContent = 'Activating…';

  fetch(STATE.activationUrl, { method: 'POST', headers: { 'Content-Type': 'text/plain' }, body: JSON.stringify({ key: key, email: email, hwid: $('machine-code-display').value }) })
    .then(function (r) { return r.json().then(function (d) { if (!r.ok) throw new Error((d && d.message) || ('HTTP ' + r.status)); return d; }); })
    .then(function (d) {
      if (d && d.success) call('on_activation_success', [email, key, d.type || 'Commercial', d.expires || 'Permanent']);
      else { restoreActBtn(); setLicenseStatus({ valid: false, error: (d && d.message) || 'Activation failed.' }); }
    })
    .catch(function () {
      call('on_activation_offline_fallback', [email, key]); restoreActBtn();
    });
}
function restoreActBtn() { var b = $('btn-activate'); b.disabled = false; b.querySelector('span').textContent = 'Activate License'; }

/* ------------------------------------------------------------------ updater */
var UPD = { armed: false, timer: null };

function updaterStart(autoDownload) {
  if (STATE.warehouse) return;
  call('updater_start', ['', autoDownload === undefined ? $('upd-auto').checked : !!autoDownload]);
  armUpdatePoller(true);
}

function starterDownload() {
  if (STATE.warehouse) return;
  call('updater_start', ['', true]);
  armUpdatePoller(true);
}

function armUpdatePoller(on) {
  UPD.armed = on;
  if (UPD.timer) { clearInterval(UPD.timer); UPD.timer = null; }
  if (!on) return;
  UPD.timer = setInterval(pollUpdater, 700);
}

function pollUpdater() {
  if (STATE.warehouse) return;
  call('updater_poll', []);
}

function onInstallResult(r) {
  if (r && r.ok) toast('Installed — restart SketchUp if asked', 'ok');
  else if (r && r.error) toast(r.error, 'err');
}

function renderUpdaterState(snap) {
  if (!snap || STATE.warehouse) return;
  var box = $('upd-state'), bar = $('upd-bar-fill'), dl = $('btn-upd-download'), ins = $('btn-upd-install'), chk = $('btn-upd-check'), notes = $('btn-release-notes');
  bar.style.width = (snap.pct || 0) + '%';
  var latest = snap.latest;
  if (latest && latest.version) { STATE._latest = latest; notes.style.display = 'flex'; }
  var busy = snap.state === 'checking' || snap.state === 'downloading';
  chk.disabled = busy; dl.disabled = busy || !latest || snap.state === 'ready'; ins.disabled = snap.state !== 'ready';
  ins.classList.toggle('btn-primary', snap.state === 'ready');

  switch (snap.state) {
    case 'checking': box.textContent = 'Checking for a newer version…'; break;
    case 'downloading':
      box.textContent = 'Downloading update' + (snap.pct ? ' — ' + snap.pct.toFixed(1) + '%' : ' — ' + snap.bytes_received + ' bytes'); break;
    case 'ready': box.textContent = (latest ? 'v' + latest.version : 'Update') + ' downloaded — press Install.'; break;
    case 'installing': box.textContent = 'Installing…'; break;
    case 'installed': box.textContent = 'Installed. Restart SketchUp if prompted.'; break;
    case 'error': box.textContent = snap.message || 'Update failed.'; bar.style.width = '0%'; break;
    default:
      if (latest) box.textContent = 'Update available: v' + latest.version + ' (installed v' + snap.installed_version + ').';
      else if (snap.message) box.textContent = snap.message;
  }
  if (busy) { $('engine-dot').className = 'dot busy'; } else if (snap.state !== 'error') { $('engine-dot').className = 'dot ok'; }
}

/* menu item "Check for Updates" opens the dialog straight at the updater */
function openUpdates() {
  showTab('acc');
  if (!STATE.warehouse) updaterStart(false);
}

/* ------------------------------------------------------------------ modal + toast */
var uiModYes = null;
function confirmBox(title, text, onYes) {
  $('modal-title').textContent = title; $('modal-text').textContent = text;
  uiModYes = onYes; $('modal').style.display = 'flex';
}
function closeModal() { $('modal').style.display = 'none'; }

function toast(msg, kind) {
  var zone = $('toast-zone');
  var t = document.createElement('div');
  t.className = 'toast' + (kind ? ' ' + kind : '');
  t.textContent = msg;
  zone.appendChild(t);
  setTimeout(function () { t.style.opacity = '0'; t.style.transition = 'opacity .3s'; }, 2400);
  setTimeout(function () { t.remove(); }, 2800);
}

function copyText(txt) {
  var ta = document.createElement('textarea');
  ta.value = txt; ta.style.position = 'fixed'; ta.style.opacity = '0';
  document.body.appendChild(ta); ta.select();
  try { document.execCommand('copy'); } catch (e) { }
  ta.remove();
}

/* keep a reference for bindActions (defined before use order) */
function bindKeys() { }
