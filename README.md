# PipMart Rush

[Play on 11i](https://11i.xyz/hu-sihan/pipmart-rush) · [中文玩法与开发说明](godot/README.md) · [48h AI Multiplayer Game Jam #1](https://11i.xyz/jam)

[![PipMart Rush](godot/listing/cover-rush.png)](https://11i.xyz/hu-sihan/pipmart-rush)

Race through a supermarket with up to three friends. Each player has 90 seconds to buy 18 items with a cart that holds 10. One scarce item appears on everyone's list. The shelves refill, and a well-aimed dash can knock an opponent down or send their cart flying.

Create a room and share the invite link or room code. Guests can open the link or choose **Join room** and paste either one. No sign-up is required. If a player disconnects, their seat and cart are held until they return or the round ends. Solo practice works offline.

The **Fastest finishes** board ranks each player's fastest complete shopping list, timed from GO to the last required scan. Both solo and multiplayer finishes qualify when connected. A timeout or automatic fourth-place settlement does not qualify.

## Controls

| Action | Keyboard |
| --- | --- |
| Move | WASD or arrow keys |
| Take a cart, pick it up again, grab a product or confirm checkout | E |
| Dash | Shift or Space |
| Find an item | F |
| Check your list | Tab or Q |

Touch players can drag to move and tap the action buttons. After checkout, walk through OUT for your next trip. Finish your list to earn 500 bonus points and leave the race. In a four-player race, the third finish ends the match. The remaining player keeps their points for items already scanned.

## Build and deploy

Open [godot/project.godot](godot/project.godot) in Godot 4.7.2 and run the main scene. To rebuild the browser version, install the matching export templates and use the standard Godot editor's **Web** preset. It writes to [web/](web/). On Windows you can also run `./godot/export_web.ps1` with the standard editor on PATH or set `GODOT4` to the executable.

Serve the export locally with `python -m http.server 4690 --bind 127.0.0.1 --directory web` and open [localhost](http://127.0.0.1:4690/).

The 11i deployment tracks the **web/** directory on **main**. After an editor export, run `node package-web.mjs` with Node.js 22 or later. The PowerShell script runs this step automatically. The 11i GitHub importer skips `.pck` files and limits the directory to 12 MB. The loader fetches the compressed engine and game data from **runtime/** via jsDelivr or GitHub, checking both hashes before use. Keep the files for releases you want to support.

Commit the generated files in `web/` and `runtime/` along with the Godot sources, then push to `main`. Keep private credentials out of the repository. The game only uses a browser publishable key.

[Third-party notices](godot/NOTICE.txt)
