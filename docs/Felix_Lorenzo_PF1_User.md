# User guide

**Instrument-Based Interactive Flight Simulator**  
Experimental branch — geographic 3D scenery

Leonida Ilijoska, Lorenzo Felix, Edoardo Fiorini

The simulator lets you select an aircraft and route, take off, fly using the instruments, and land at the destination. Both branches behave the same in flight; this version additionally displays geographic 3D terrain and regional lakes.

## 1. Run the simulator

1. Install the full desktop version of Racket 9.3 with DrRacket. Extract the archive and keep `source/` and `resources/` together.
2. If Sludges is not installed, run `raco pkg install --auto sludges` in a terminal using the `raco` from your Racket installation.
3. Open `source/launcher.rkt` in DrRacket and press **Run**. The language level is already recorded in the file.

You can also run `racket source/launcher.rkt` from the project root in a desktop session. The program opens fullscreen. Map tiles and terrain elevations require an internet connection, but you can start a flight without waiting for them to finish loading.

## 2. Choose your route and aircraft

The left map selects **Departure**, and the right map selects **Arrival**. Each has its own center and zoom. An asterisk marks the active map, which receives keyboard navigation. Clicking a loaded panel sets its endpoint, whether or not it is the active map. Both endpoints initially point near Bologna, Italy; both maps start at zoom 12.

| Menu input | Effect |
| --- | --- |
| C | Switch the active map. |
| Arrow keys | Pan the active map by one tile. |
| + / - | Zoom the active map in or out, preserving its geographic center. |
| Click a loaded map | Set its departure or arrival point. |
| 1–9 | Start the selected aircraft. |
| Esc | Close the simulator. |

The maps download independently. If the active panel is still loading, wait for its image before panning or zooming that panel. Switching to the other map remains possible. Navigation does not change previously selected endpoints; click the new location to select it. For a first flight, choose nearby departure and arrival points, preferably a few kilometres apart, and select **4**, the Cessna 172.

| Number | Aircraft |
| --- | --- |
| 1 | B-2 Spirit |
| 2 | Boeing 737 |
| 3 | Spitfire |
| 4 | Cessna 172 |
| 5 | Quicksilver MX |
| 6 | Piper Cub |
| 7 | SR-71 Blackbird |
| 8 | Bell X-2 |
| 9 | Experimental test plane |

## 3. Fly the aircraft

| Flight input | Effect |
| --- | --- |
| W / S | Increase or decrease throttle by five percentage points (0–100%). |
| Up / Down | Increase or decrease pitch by one degree. |
| Left / Right | Bank left or right by two degrees; ground roll keeps wings level. |
| Space | Reset pitch and bank to zero without changing throttle. |
| V | Toggle the windshield wiper. |
| Esc | Return to a fresh aircraft menu from flight, crash or completion. |

You begin parked with zero throttle. Press W repeatedly to build power and airspeed, then tap Up to raise the nose gradually. The aircraft lifts off when the ground-step conditions permit positive altitude. Use small pitch adjustments to climb or descend, and bank gently to turn. To finish a turn, bring the wings level. Pitch, bank and throttle settings persist after releasing the keys.

### Read the cockpit

| Instrument | Reading |
| --- | --- |
| Airspeed indicator | Knots (kt). |
| Altimeter | Feet above the simulation's departure datum. |
| Vertical speed indicator | Feet per minute (ft/min); positive is climb, negative is descent. |
| Compass | Heading in degrees; north is 0°, east is 90°. |
| Artificial horizon | Pitch and bank relative to level flight. |
| Throttle / yoke | Current throttle setting and roll indication. |
| Map | Current geographic position and heading; zoom generally decreases as altitude increases. |

The cockpit map shows the aircraft, not a dedicated destination waypoint or distance-to-go display. Use the route you selected and the compass/map to navigate. Clouds animate in flight. Weather is selected at the beginning; toggle the wiper in rain.

The 3D scenery loads progressively. Hills and regional Alpine lakes are visual aids only; they do not affect the aircraft or collide with it. The lake mask is incomplete outside its bundled region. See [renderer-docs.md](../renderer-docs.md) for technical details.

## 4. Land and complete the route

1. Reduce throttle with S and lower the nose gently to descend.
2. As the altimeter approaches zero, level the wings and raise the nose gently to reduce descent rate. Aim for a small negative vertical speed at ground contact.
3. A safe touchdown within 500 metres of the selected arrival point completes the route and starts fireworks and music. A safe touchdown elsewhere returns the aircraft to ground roll, allowing another takeoff. An unsafe touchdown starts the crash animation and sound.

| Safe touchdown criterion | Required value |
| --- | --- |
| Vertical speed | −5 to 0 m/s (approximately −984 to 0 ft/min). |
| Pitch | −10° to +15°. |
| Bank | Within ±15°. |

All three conditions must be satisfied. On a safe landing, altitude, vertical speed, pitch and bank are reset to zero; the aircraft retains its horizontal motion. Passing over the arrival without landing does not finish the route. The ground is always the zero-altitude plane, not a model of actual airport elevation or runway geometry.

Press Esc after a crash or completion to select a new flight. Press Esc in the menu to quit.

## 5. Troubleshooting

- If Sludges is missing, install it as described above and reopen DrRacket.
- If artwork or audio is missing, check that the extracted `resources/` folder remains beside `source/`.
- If a map is blank, allow its request to finish and check the connection. Pan or zoom to request a different tile if a tile fails. Terrain appears only after the departure elevation is available; surrounding tiles appear as they load. The simulator can still fly using its instruments.
- If the experimental test plane behaves unexpectedly, use one of the other eight aircraft. It deliberately uses extreme parameters and has a previously documented numerical-instability issue.

This is an educational simulator with simplified physics, not a real-world navigation or pilot-training tool.

[Return to the README](../README.md)
