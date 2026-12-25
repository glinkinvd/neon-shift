# Neon Shift multiplayer

The browser campaign works directly from `index.html`. Online co-op and deathmatch use the same gameplay simulation in the Node.js server and support two to four players per room.

## Start the server

Node.js 22 or newer is required. The server uses Node's built-in HTTP module and a small WebSocket framing module, so it has no npm dependencies.

From the project directory:

```powershell
node server/index.js
```

On Windows, `Play Online.cmd` starts the same server in a terminal.

Or, from the `server` directory:

```powershell
npm start
```

Open [http://localhost:8765](http://localhost:8765). Choose **Кооператив** or **Deathmatch**, create a room and share its six-character invitation code. The other players open the game, choose an online mode, enter the same server address and room code, and join. The room host starts the match when at least two players are connected.

The server listens on port 8765 and all network interfaces. Players on another computer can open `http://<server-ip>:8765` and the game will automatically use that address for WebSocket connections. If using a separately hosted page or opening the game from disk, enter `ws://<server-ip>:8765/ws` in the server field. A publicly accessible deployment can serve the same HTTP and WebSocket endpoints through a TLS reverse proxy, using `https://` and `wss://` URLs. The `PORT` and `HOST` environment variables override the listener address.

## Gameplay

- Each client uses its own full viewport, WASD or arrow keys, mouse aim, left-click fire, right-click melee, Space dash, F reload, and 1–3 to select weapons.
- In co-op, hold E beside an injured teammate to revive them. If a surviving teammate remains, a downed player also respawns after nine seconds.
- In deathmatch, pick up weapons from the arena pads. The first player to five kills wins.
- Escape opens your local menu during an online match. The server and other players continue playing. The room creator can start another match, and if they leave the host role passes to a remaining participant.

## Architecture and verification

`game-world.js`, `world-geometry.js` and `guard-ai.js` are shared by the standalone browser and the server. Each online room owns an authoritative 60 Hz simulation. Clients send normalized controls and action commands; the server computes movement, collisions, AI, ammunition, projectiles, health, doors, pickups, revives and scoring. Clients receive state snapshots at 30 Hz and interpolate positions and headings.

Run the server and simulation tests with:

```powershell
node --test server/server.test.js server/layout.test.js
```

On Windows with Microsoft Edge installed, the browser integration check is:

```powershell
node tests/browser.cjs
```
