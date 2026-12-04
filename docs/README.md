# How to Display a Map
Use (display_map (make-Position DELTA_X DELTA_Y DELTA_Z) INITIAL_COORDINATE altitude heading)
with to 

# MILESTONE

**Instrument-Based Interactive Flight Simulator**

Leonida Ilijoska, Lorenzo Felix, Edoardo Fiorini, as of the 25 November 2026

- Implemented simplified flight physics for thrust, drag, lift, gravity, and stall. Each step updates the aircraft’s position, altitude, airspeed, vertical speed, and heading.
- Connected the physics, keyboard controls, and cockpit in `source/main.rkt`. The simulation starts in flight from an editable initial condition and stops updating at or below zero altitude. Run `source/main.rkt` in DrRacket to start it.
- Added keyboard controls for the first interactive version. Up and Down change pitch, Left and Right change roll, W and S change throttle, and Space levels the aircraft. Banking changes heading through the flight model. Mouse controls and pause and resume are still pending.
- Built the cockpit with an altimeter, airspeed indicator, compass, artificial horizon, vertical speed indicator, and throttle display. The yoke rotates with the aircraft’s roll. The physics uses metric units and the instruments display feet, knots, and feet per minute.
- Revised the data model from the proposal. The local position stores east and north coordinates plus heading so navigation can use the direction of travel. Throttle uses an integer percentage to match the cockpit display and keyboard increments. The `big-bang` loop uses `Aircraft` as its state for this milestone, since the cockpit and physics only need the aircraft’s current values. Destination and flight status are planned for navigation integration.
- Started a separate OpenStreetMap tile prototype that converts geographic coordinates and zoom to tile indices. The moving map, aircraft marker, and destination selection and arrival checks are pending. The tile prototype currently has a position accessor error.
- Added design-recipe examples and tests for flight physics, controls, and cockpit rendering. The flight-physics suite passed all 94 checks. The control-limit test expectations still reflect the earlier pitch and roll limits. Cockpit and keyboard tests could not run in the command-line environment because Racket’s GUI failed to initialize.

# AFTER MILESTONE

- Added plane types (not in the proposal). A new `Airframe` struct in `source/model.rkt` holds the numbers that differ between planes: mass, maximum thrust, wing area, drag and lift coefficients, stall angle, and cruise speed. There are eight real aircraft: Northrop B-2 Spirit, Boeing 737-800, Supermarine Spitfire Mk IX, Cessna 172 Skyhawk, Quicksilver MX Sprint (ultralight), Piper J-3 Cub (steel-tube and fabric), Lockheed SR-71 Blackbird, and Bell X-2. Mass, wing area and thrust come from published figures; propeller thrust is estimated from engine power. Induced drag and lift slope are derived from each wing's aspect ratio, so long thin wings (737) behave differently from short delta wings (SR-71). The lift at zero angle of attack is set so each plane flies level at its own cruise speed. Why: the proposal used a single plane, and different planes make the simulator more interesting while reusing the same physics.
- Changed the physics so that every function that used a plane constant now takes an `Airframe` as an argument, including `step-aircraft`. Gravity and air density stay as constants because they describe the environment, not the plane. We chose passing the plane over using `set!` on a "current plane" variable. That keeps the physics free of side effects and easy to test, which follows the course guideline to avoid `set!` unless it clearly improves the program.
- Run `source/launcher.rkt` in DrRacket and press a number to choose an aircraft. The cockpit opens with the aircraft at rest on the ground. Use W to build throttle and Up to raise the nose. The aircraft lifts off when the flight physics produces positive altitude.
- Added tests for every plane type: each one holds roughly level flight at its own cruise speed, keeps the physical invariants, and behaves differently from the others (for example, the light plane climbs if it is flown at airliner speed).

Developer notes:
1) program requires Advanced Student Language.
2) Sometimes DrRacket has an issue with the three lines that it adds at the top to add metadata, sometimes they do appear in the files and DrRacket cant run until they are removed and re added. currently it should work. 

## Experimental cockpit terrain

In the sandbox, launch `source/launcher.rkt`, select a departure on the map, and choose an aircraft. The cockpit loads scenery in the background and streams more as you fly. The scenery is visual only. Ground contact still uses the simulator's flat-ground model.

The terrain loader keeps tiles only while the scene needs them. Revisiting an area downloads its tiles again.

Scenery uses [OpenStreetMap Shortbread vector tiles](https://shortbread-tiles.org/schema/1.0/) to display water, major roads and runways. The [public OpenStreetMap vector server policy](https://operations.osmfoundation.org/policies/vector/) requires local caching. To test against another Shortbread server, set `RACKET_FLIGHT_VECTOR_HOST` and `RACKET_FLIGHT_VECTOR_PATH` to its HTTPS host and tile path prefix, including the trailing slash. It uses [Mapzen Terrain Tiles](https://registry.opendata.aws/terrain-tiles/) for elevation. See the [elevation source credits](https://github.com/tilezen/joerd/blob/master/docs/attribution.md) or [report an OpenStreetMap issue](https://www.openstreetmap.org/fixthemap).
