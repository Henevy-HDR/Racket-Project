# User guide

**Instrument-Based Interactive Flight Simulator**

Leonida Ilijoska, Lorenzo Felix, Edoardo Fiorini

The simulator lets you take off, fly, and land from a fullscreen cockpit. You can choose an aircraft, set a departure on the map, and see how throttle, pitch, and bank change your flight. Each aircraft uses the same simplified physics with different aircraft parameters.

## Run the simulator

1. Use the full desktop installation of Racket 9.3, which includes DrRacket. Extract the project archive and keep `source/` and `resources/` together.
2. If `sludges` is missing, install it from a terminal with `raco pkg install --auto sludges`. Use the `raco` that comes with the same Racket installation as DrRacket.
3. Open `source/launcher.rkt` in DrRacket and click **Run**. The file already records its language level.

From the project folder, `racket source/launcher.rkt` also launches the simulator in a desktop session. The maps and terrain use an internet connection. You can start a flight while the tiles are still loading.

## Choose a route and aircraft

The **Departure** map is on the left and the **Arrival** map is on the right. The arrow keys move both maps one tile at a time. Press **+** or **−** (the hyphen key) to zoom. Once the current tile is visible, click the corresponding panel to set a point. Both points start near Bologna, Italy, so you can also fly without making a selection. The arrival point is stored for the flight. There is no arrival message or completion check.

Press the number beside an aircraft to start. For a first flight, choose **4** for the Cessna 172 Skyhawk. **1–8** are aircraft based on real models, and **9** selects the test plane.

## Fly

| Key | Effect |
| --- | --- |
| **W** / **S** | Raise or lower throttle by five percentage points. |
| **Up** / **Down** | Raise or lower the nose by one degree. |
| **Left** / **Right** | Bank the aircraft by two degrees. The wheels hold the wings level on the ground. |
| **Space** | Reset pitch and bank to zero. Throttle stays at its current setting. |
| **V** | Toggle the windshield wiper. |
| **Esc** | Return to the aircraft menu from flight or after a crash. Press again in the menu to quit. |

You start parked with zero throttle. Press **W** repeatedly to build power. As the airspeed rises, tap **Up** several times to raise the nose gradually. Watch the altimeter and vertical speed indicator. A positive altitude means you have lifted off. Once airborne, use small pitch changes to control the climb and a gentle bank to change heading. To end a turn, bring the wings level. Pitch and bank settings persist when you release the keys.

The airspeed indicator reads in knots, the altimeter in feet, and the vertical speed indicator in feet per minute. The compass shows heading in degrees, and the artificial horizon shows pitch and bank. The marker on the cockpit map shows the aircraft's position and direction. The tile covers a wider area as you climb.

Weather is chosen at the start of each flight. Use **V** to clear the windshield in rain. Terrain elevation appears through the windshield as tiles load. If the map or terrain stays blank, check your connection or try again later. You can still fly using the instruments.

## Land and take off again

1. Reduce throttle with **S** and lower the nose a little with **Down** to begin descending.
2. As the altimeter approaches zero, raise the nose gently with **Up** to reduce the descent rate. Aim for the vertical speed indicator to be near zero at touchdown.
3. When you reach zero altitude, a descent of **5 m/s or less** (about **984 ft/min down**) returns the aircraft to the ground roll. Pitch, bank, and vertical speed reset to zero. You can keep rolling or build power for another takeoff.

Touchdown is judged by vertical speed (−5 to 0 m/s), pitch (−10° to 15°), and bank (±15°). The simulator uses flat ground at zero altitude. Safe touchdown starts the completion animation; unsafe touchdown starts the crash animation.

The hills you see through the windshield are scenery. Touchdown uses the same flat ground everywhere. After a crash, press **Esc** to return to the aircraft menu.
