/* PhonePad · use an iPhone as a game controller in the browser, over Bluetooth (Web Bluetooth: Chrome or Edge).
   The phone runs the PhonePad app (ios/). It is a Bluetooth LE peripheral; each change of its buttons arrives as
   3 bytes: [player 1|2, button bits 0–7, button bits 8–15], plus a copy every 250 ms. A phone that goes quiet for
   2 s has its buttons released. The UUIDs and bit order must match ios/PhonePad/PadLink.swift.

   PhonePad.qr(player)          a phonepad:// link with a code made for this page and player: show it as a QR code
   PhonePad.qrSvg(player, px)   the same link as an <svg> string (needs qr.js loaded first)
   PhonePad.pair(player)        ask the browser for the phone that scanned that player's code (call it from a click)
   PhonePad.pair()              pick any PhonePad from the browser's list, no code
   PhonePad.state(player)       {left: true, a: true, …} for the buttons held now
   PhonePad.onButton(f)         f(player, name, down) on every press and release
   PhonePad.onChange(f)         f() when a phone connects, disconnects or changes player
   PhonePad.list()              [{name, player, on, busy, err}]
   PhonePad.supported()         false in Safari and Firefox, and on pages not served over https (localhost is fine) */
(function (root) {
  const SVC = 'a5f0f001-6a1c-4e4b-9a55-af0000000001', CHR = 'a5f0f002-6a1c-4e4b-9a55-af0000000001';
  const BUTTONS = ['left', 'right', 'up', 'down', 'x', 'y', 'a', 'b', 'c', 'z', 'l', 'r', 'start', 'select'];
  const pads = [];
  const changeSubs = [], buttonSubs = [];
  const emit = () => changeSubs.forEach(f => { try { f() } catch (_) {} });
  const supported = () => !!(root.navigator && navigator.bluetooth && root.isSecureContext);

  // one 4-hex code per player, new each time the page loads; the phone advertises a UUID ending in it
  const CODE = [0, 1, 2].map(() => Math.floor(Math.random() * 65536).toString(16).padStart(4, '0'));
  const codeSvc = pl => 'a5f0f003-6a1c-4e4b-9a55-af000000' + CODE[pl];
  const qr = (pl = 1) => 'phonepad://pair?c=' + CODE[pl] + '&p=' + pl;
  const qrSvg = (pl = 1, px = 160) => root.QR ? root.QR.svg(qr(pl), px) : '';

  let held = { 1: {}, 2: {} };
  function recompute() {
    const now = performance.now(), next = { 1: {}, 2: {} };
    for (const r of pads) if (r.on && now - r.last < 2000) Object.assign(next[r.player || 1], r.st);
    for (const pl of [1, 2]) for (const n of BUTTONS) {
      const was = !!held[pl][n], is = !!next[pl][n];
      if (was !== is) buttonSubs.forEach(f => { try { f(pl, n, is) } catch (_) {} });
    }
    held = next;
  }
  setInterval(recompute, 500);   // lets go of the buttons of a phone that went quiet

  function parse(r, dv) {
    if (!dv || dv.byteLength < 3) return;
    const pl = dv.getUint8(0) === 2 ? 2 : 1, bits = dv.getUint8(1) | (dv.getUint8(2) << 8), st = {};
    BUTTONS.forEach((n, i) => { if ((bits >> i) & 1) st[n] = true });
    const moved = pl !== r.player; r.player = pl; r.st = st; r.last = performance.now();
    recompute();
    if (moved) emit();
  }
  async function attach(r) {
    if (r.busy) return; r.busy = true; emit();
    try {
      const srv = await (await r.dev.gatt.connect()).getPrimaryService(SVC);
      const ch = await srv.getCharacteristic(CHR);
      ch.addEventListener('characteristicvaluechanged', e => parse(r, e.target.value));
      await ch.startNotifications();
      try { parse(r, await ch.readValue()) } catch (_) {}
      r.on = true; r.tries = 0; r.err = null;
    } catch (e) { r.on = false; r.err = e && e.message }
    r.busy = false; emit();
  }
  async function pair(pl) {
    if (!supported()) throw new Error('This browser has no Web Bluetooth. Use Chrome or Edge, over https.');
    const dev = await navigator.bluetooth.requestDevice(pl
      ? { filters: [{ services: [codeSvc(pl)] }], optionalServices: [SVC] }
      : { filters: [{ services: [SVC] }] });
    let r = pads.find(x => x.dev.id === dev.id);
    if (!r) {
      r = { dev, name: dev.name || 'iPhone', player: 0, st: {}, last: 0, on: false, tries: 0 };
      pads.push(r);
      dev.addEventListener('gattserverdisconnected', () => {
        r.on = false; r.st = {}; recompute(); emit();
        // the phone locked or walked away: try to get it back a few times, no new pairing needed
        if (r.tries++ < 5) setTimeout(() => attach(r), 1500 * r.tries);
      });
    }
    await attach(r);
    return { name: r.name, player: r.player, on: r.on };
  }
  const list = () => pads.map(r => ({ name: r.name, player: r.player, on: r.on, busy: !!r.busy, err: r.err || null }));

  root.PhonePad = {
    BUTTONS, supported, qr, qrSvg, pair, list,
    state: (pl = 1) => Object.assign({}, held[pl]),
    onButton: f => buttonSubs.push(f),
    onChange: f => changeSubs.push(f),
  };
})(typeof window !== 'undefined' ? window : this);
