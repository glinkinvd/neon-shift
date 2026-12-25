# Level layout and clearance

## What caused the obstructions

The campaign combines four translated wings and an eastern annex. The original core maps used handwritten wall segments. The other rooms used side and offset pairs to cut holes in perimeter walls. Furniture was authored separately in local coordinates. The assembler moved everything into world space without checking how the pieces met.

The apparent randomness came from independent prop coordinates, a repeated annex furniture template, and a scatter pass for decorative litter. Only the walls, furniture and intact doors or glass affect movement. Before the changes, 64 prop and doorway pairs in the generated rooms overlapped a 40-pixel approach. One tram also intersected a wall. Tests that visited a guard in each wing could pass by taking a different entrance.

## How to edit a map

- [zones.js](zones.js) contains the five core layouts. Each passage describes the actual gap between wall ends as `[x, y, width, height, optionalKind]`. Use `"door"` or `"glass"` for a breakable fixture. Leave the kind out for an open passage.
- [expanded-zones.js](expanded-zones.js) places the other rooms, inter-wing connections and service annexes. The room wall cut, threshold and fixture share the same opening. Connection pairs specify the local center and opening width in north, south, west and east order.
- [level-features.js](level-features.js) defines the arena and shared layout helpers. A prop is `[kind, x, y, width, height, optionalFront]`. The dimensions are always the final collision footprint. The front defaults to south. Use `"n"`, `"e"`, `"s"` or `"w"` to orient furniture. Use `row` for repeated equipment and `station` to place a desk or console with matching chairs.
- [prop-sprites.js](prop-sprites.js) rotates the artwork within that footprint. The sprite cache includes the facing, and server lights use the same transform as the cabinet.
- The standalone Godot campaign keeps its first three layouts in [zones.gd](https://github.com/glinkinvd/neon-shift/blob/godot/data/zones.gd). Its exits are local to each sector. Keep its furniture footprints and directions synchronized with the matching cores.

## Protected space

Players and guards have a 10-pixel radius. Assembly reserves the full width of every opening plus 40 pixels on each side, explicit rectangular travel lanes, 60 × 60 spawn and exit areas, and 24 × 24 guard and pickup areas. An invalid layout fails with its sector and coordinates. Doors and glass still require a breach where present. The 14-pixel navigation grid plans through them, while movement collides with them until they break.

| Map | Solid props | Openings | Breakable fixtures | Protected lanes |
| --- | ---: | ---: | ---: | ---: |
| Club | 59 | 30 | 15 | 13 |
| Relay | 58 | 30 | 15 | 16 |
| Rooftop | 55 | 29 | 15 | 14 |
| Motel | 61 | 31 | 17 | 16 |
| Depot | 57 | 26 | 15 | 19 |
| Arena | 13 | 4 | 2 | 4 |

## Verification

Run `node --test server/server.test.js server/layout.test.js` from the project root. The layout tests check connectivity of every open navigation cell, room labels, both approaches to each opening, four-player spawns, pickups and objectives. They move an actor across the center and both edges of each opening in both directions. They also close each of the six wing and annex connections in turn and check for alternate routes.

On Windows, `node tests/browser.cjs` checks the browser game and two networked clients using Edge. The optional cross-version layout test runs when the [Godot branch](https://github.com/glinkinvd/neon-shift/tree/godot) is checked out in `./godot`.
