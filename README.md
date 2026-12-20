# PipMart Rush

[Play on 11i](https://11i.xyz/hu-sihan/pipmart-rush) · [48h AI Multiplayer Game Jam #1](https://11i.xyz/jam)

Race up to three friends through a toy supermarket. Your shopping list has 12 items and your cart holds 10. Dash into other carts to steal missing items, and make multiple trips to the checkouts before the 90-second timer runs out. Each needed item scores 100. A finished list earns a 500-point bonus. Extras are returned.

Use **Invite** to copy the room link. Guests play without registration and bots take empty seats. The game uses Three.js, a Canvas fallback and the iuiu SDK for room admission, synchronized play, host migration and leaderboard run tokens. The room host simulates the match. Run tokens protect score submission, but the platform does not re-simulate gameplay.

## Controls

Move with WASD, arrows or drag. Use E to take a cart, grab goods or start scanning. Press Space or Shift to dash. Tab or Q opens the list. Touch players can use the on-screen buttons. The first cart is issued when you press Play.

## Build

Use Node.js 22 or later.

```sh
npm ci
npm test
npm run dev
```

Open [local practice](http://127.0.0.1:4688/?practice=1&lang=en) or [中文练习](http://127.0.0.1:4688/?practice=1&lang=zh). Remove the practice parameter to use the live backend. Run `npm run build` for a self-contained `dist/index.html`.

The committed `assets/world.bin` contains the optimized 3D scene. The optional `pack-world.mjs` is for rebuilding that pack from the original sibling Godot art workspace. Regular builds need only this repository. The project config contains a browser publishable key. Account credentials are not included. Forks should configure their own project and invite URL before publishing.

## Credits

PipMart supermarket and grocery illustrations created for the game. Character models from [Kenney Mini Characters](https://kenney.nl/assets/mini-characters) (CC0). Fredoka by The Fredoka Project Authors under the SIL Open Font License. See [third-party notices](NOTICE.txt).
