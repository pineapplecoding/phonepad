# PhonePad

Use an iPhone as a game controller for browser games, over Bluetooth. No server, no Wi-Fi pairing, no account.

- **`ios/`** is the iPhone app: a landscape pad with a floating stick, six arcade buttons (X Y Z / A B C), L, R, Start and Select, plus a Dash button that double-taps the direction you hold.
- **`web/phonepad.js`** is the browser side: one small script with no dependencies, using Web Bluetooth.
- **`web/index.html`** is a demo page: two players, their pairing codes, the buttons they hold and a dot each to move.

Two phones can play at once, one as Player 1 and one as Player 2.

## How players connect

1. Open PhonePad on the iPhone.
2. The game shows a QR code for each player. Point the iPhone's Camera at it and tap the link: PhonePad comes to the front on that player.
3. Press **Pair** in the game. The browser lists only the phone that scanned that code: pick it and play.

If the phone locks or walks out of range, the game reconnects on its own when it comes back. A phone that goes quiet for 2 seconds has its buttons released, so nobody keeps running into a wall.

## Requirements

- **Game:** Chrome or Edge on macOS, Windows, ChromeOS or Android, on a computer with Bluetooth. The page must be served over https (or from `localhost`). Safari and Firefox have no Web Bluetooth.
- **Phone:** iPhone or iPad on iOS 17 or later.

## Add it to your game

```html
<script src="qr.js"></script>        <!-- only needed for PhonePad.qrSvg -->
<script src="phonepad.js"></script>
<div id="code"></div>
<button id="pair">Pair</button>
<script>
  document.getElementById('code').innerHTML = PhonePad.qrSvg(1, 160);   // player 1's code
  document.getElementById('pair').onclick = () => PhonePad.pair(1);     // must run inside a click

  // either poll each frame…
  function update() {
    const s = PhonePad.state(1);          // {left: true, a: true, …}
    if (s.left) player.x -= 3;
  }
  // …or listen for presses and releases
  PhonePad.onButton((player, name, down) => console.log(player, name, down));
</script>
```

| Call | What it does |
| --- | --- |
| `PhonePad.qr(player)` | The `phonepad://` link for that player's code (draw it with any QR library) |
| `PhonePad.qrSvg(player, px)` | The same link as an `<svg>` string, using the bundled `qr.js` |
| `PhonePad.pair(player)` | Asks the browser for the phone that scanned that player's code. Call it from a click or key press |
| `PhonePad.pair()` | Picks any PhonePad from the browser's list, without a code |
| `PhonePad.state(player)` | The buttons that player holds right now |
| `PhonePad.onButton(f)` | `f(player, name, down)` on every press and release |
| `PhonePad.onChange(f)` | `f()` when a phone connects, disconnects or changes player |
| `PhonePad.list()` | The phones paired on this page: `[{name, player, on, busy, err}]` |
| `PhonePad.supported()` | `false` where Web Bluetooth is missing |

Button names: `left` `right` `up` `down` `x` `y` `z` `a` `b` `c` `l` `r` `start` `select`.

The codes change each time the page loads, so a QR code on screen pairs with this page only.

## Build the app

You need a Mac with Xcode 15 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
cd ios
xcodegen generate
open PhonePad.xcodeproj
```

In Xcode, pick your team in the PhonePad target's **Signing & Capabilities** tab and change the bundle identifier (`com.example.phonepad`) to one of yours. Plug in the iPhone and press Run. A free Apple account works; its apps stop opening after 7 days and need to be run from Xcode again.

## Protocol

For writing your own client (a desktop app, a game engine plugin) or your own pad.

The phone is a Bluetooth LE peripheral with one service and one characteristic:

| | UUID |
| --- | --- |
| Service | `a5f0f001-6a1c-4e4b-9a55-af0000000001` |
| Characteristic (read, notify) | `a5f0f002-6a1c-4e4b-9a55-af0000000001` |

Each value is 3 bytes: `[player (1 or 2), button bits 0–7, button bits 8–15]`. It is sent on every change and again every 250 ms.

| Bit | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Button | left | right | up | down | x | y | a | b | c | z | l | r | start | select |

**Pairing codes.** The QR code holds `phonepad://pair?c=<4 hex digits>&p=<1|2>`. After scanning it, the phone switches to that player and advertises `a5f0f003-6a1c-4e4b-9a55-af000000<code>` in place of the service UUID, so the game can ask for that one phone with a `requestDevice` filter. Without a scanned code it advertises the service UUID itself.

## License

MIT
