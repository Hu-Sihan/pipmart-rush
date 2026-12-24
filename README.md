# PipMart Rush

[Play on 11i](https://11i.xyz/hu-sihan/pipmart-rush) · [中文玩法与开发说明](godot/README.md) · [48h AI Multiplayer Game Jam #1](https://11i.xyz/jam)

[![PipMart Rush](godot/listing/cover-rush.png)](https://11i.xyz/hu-sihan/pipmart-rush)

Choose a store before you start a solo game or create a room. Race against AI or invite up to three friends with a room code or link. Each store has its own leaderboard.

| Store | Goal | Leaderboard |
| --- | --- | --- |
| Supermarket | Finish as many shopping lists as you can in four minutes. Each required item scanned earns 100 points and each completed list adds 500. | Highest final score |
| Bakery | Collect the essentials, check out, load your car and drive away within 90 seconds. | Number of successful finishes |
| Twin Loop | Ride the conveyors and cross the ice arena. Shop for the essentials and drive out as quickly as you can. | Fastest completed run |

In the Bakery and Twin Loop, take paid bags to your trunk. Once you have delivered all required items, interact at the driver’s door. Your car drives onto the road automatically and the camera follows until you cross the boundary. A timeout or forfeit earns no finish. If three players finish, the remaining player can keep going or forfeit.

## Controls

| Action | Keyboard |
| --- | --- |
| Move | WASD or arrow keys |
| Take or recover a cart or basket, pick up goods, check out, load bags or enter your car | E |
| Dash or use the basket’s speed boost | Shift or Space |
| Use a power-up or find a product when available | F |
| Throw a product in the direction you face | R |
| Check your list | Tab or Q |

On a touchscreen, drag to move and tap the action buttons. A cart holds ten items and a basket holds five. Visit a sampling table for a power-up. You can hold one at a time. Watch for dropped goods on the floor. Anyone can pick them up.

## Build and deploy

Open [godot/project.godot](godot/project.godot) in Godot 4.7.2 and run the main scene. The public project includes the three playable stores and their shared assets. It runs without editor plugins.

Install the matching export templates and use the editor’s **Web** preset to export to `web/index.html`. To preview the uncompressed build, run `python -m http.server 4690 --bind 127.0.0.1 --directory web` from the repository root and open [localhost](http://127.0.0.1:4690/).

After checking the export, run `node package-web.mjs` with Node.js 22 or later. The loader fetches the compressed engine and game data from `runtime/` via jsDelivr or GitHub and checks their hashes. Keep the binaries used by any releases you still support.

The 11i deployment tracks `web/` on `main`. Publish the Godot sources, the updated loader and the matching runtime files together. Keep private credentials out of the repository.

[Third-party notices](godot/NOTICE.txt)
