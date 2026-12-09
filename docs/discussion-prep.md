# PF1 discussion prep

**Instrument-Based Interactive Flight Simulator**

Leonida Ilijoska, Lorenzo Felix, and Edoardo Fiorini

The [project guide](Project%20guide.pdf#page=7), §4, describes a 20–30 minute in-person interview in English. The group’s slot is within **10 December 2026, 09:00–12:30, room C1.04**. Confirm the exact assigned time, bring the laptop, and have all three members there. Everyone should be ready to explain the full program, including a part they did not write. The guide says English fluency is outside the grading criteria. Accurate explanations and familiarity with the work matter.

Demonstrate the **submitted version** (main). Answers marked **sandbox** describe the 3D-scenery experiment that was left out of the submission; use them only if the TA asks how the project evolved.

| If asked about… | Submitted version (main) | Experimental sandbox (not submitted) |
| --- | --- | --- |
| Aircraft | Nine: eight real aircraft plus **9**, an experimental test plane | The same nine |
| Escape | Returns from flight, crash or completion to the menu; Escape in the menu closes the simulator | The same |
| Scenery | A raster cockpit map, sky, clouds, and windshield weather | Adds a 3D elevation mesh through the windshield |
| Landing | Flat ground; a safe touchdown within 500 m of the arrival completes the route | The same flat-ground rule, even over rendered hills |
| Tests (9 December) | All 577 checks in `test.rkt` pass | Not re-checked |

## Rehearse the demo

1. **Before the interview**, run [launcher.rkt](../source/launcher.rkt) in DrRacket with `sludges` installed. Keep the `source/` and `resources/` folders together. Confirm which checkout you will show.
2. **Introduce the project and team.** Have each person give one concrete contribution, point to its code or tests, and name one part written by someone else that they can explain.
3. **Show the route picker.** Pan with the arrows, zoom with plus or minus, and choose departure and arrival once a tile appears. If tiles are unavailable, use the default departure near Bologna and continue with the instruments.
4. **Fly the Cessna 172 with 4.** Build throttle with W and tap Up as speed rises. Show how the instruments distinguish a ground roll from liftoff. Bank briefly, show the difference between instantaneous roll and gradually changing heading, then use Space to level the aircraft.
5. **Show a rehearsed landing if time allows.** Descend toward zero altitude and watch the vertical speed indicator. A gentle, level touchdown within 500 m of the arrival point starts the fireworks; elsewhere it leads to a ground roll. Have a rehearsed low-altitude case if you also want to demonstrate a crash. Escape returns to the menu.
6. **Open the code.** Be ready to trace one key, one tick, and one deterministic test. Keep `main.rkt`, `physics.rkt`, `mapping.rkt`, and `test.rkt` open. 
A 25-minute rehearsal can use two minutes for the overview and contributions, five for the demo, eight for code and data structures, five for tests, and five for changes and follow-ups. The TA may choose a different order. Practise answering in one or two sentences before expanding with an example.

## Overview, contributions, and scope

**1. What does your project do?**

We built a Racket flight simulator with a fullscreen aircraft menu and an instrument cockpit. The player chooses a departure and an arrival, takes off, controls pitch, bank, and throttle, and completes the route by landing safely near the arrival point. The map tracks the aircraft from its departure and the instruments show the resulting motion.

**2. What is the main idea you want to demonstrate?**

A control changes an input to the physics, the next tick changes the aircraft state, and the instruments display that state. Pressing Right shows this clearly. Roll changes immediately, then the compass heading changes as the physics integrates the turn.

**3. What did each person contribute?**

Use the examples below to prepare an answer. These commits show work in Git. Confirm shared work, design, review, testing, and integration with the team before assigning credit.

| Member | Git examples | Code to be ready to explain |
| --- | --- | --- |
| Leonida Ilijoska | Cockpit work in `65f75a3`, clouds in `64cebf8`, cloud and rain animations in `a3097e4` | Instrument drawing, cloud movement, and the rain and wiper layers |
| Lorenzo Felix | Launcher in `7459f8a`, early takeoff work in `e338647`, touchdown in `c7d20ed`, and sandbox rendering in `d2feed2` | Event dispatch, takeoff and landing, and the experimental rendering pipeline |
| Edoardo Fiorini | Tile mapping in `1eaa2f6`, zoom in `da3c529`, and map selection and marker placement in `4c65f5b` | Coordinate conversion, selection within a tile, and the aircraft marker |

**4. How would you answer “What did you personally do?”**

Name a concrete task, the function or module it affected, and one decision or test you can explain. For example, someone who implemented altitude-based zoom could show `altitude->zoom`, explain why a higher altitude calls for a wider area, and point to a zoom-boundary test. Each team member should prepare their own example.

**5. Which version are you demonstrating?**

The submitted version: nine aircraft, the raster map, and 2D sky and weather. The sandbox experiment added 3D terrain in the windshield; we left it out to keep the submission simpler and more predictable.

**6. What changed from the original proposal?**

The proposal described one aircraft state and a simulated map, with live map tiles as a possible extension. The current simulator has multiple airframes, live raster tiles, and separate menu, flight, crash, and completion states. Takeoff and landing, optional in the proposal, became part of the flight loop. The README lists every change and why. Cockpit controls use keys, and the mouse selects route points. [Original proposal](Project%20proposal.pdf)

**7. Why did the design evolve?**

One airframe structure let us change aircraft parameters while sharing the same simulation. Adding a route picker and the crash and completion scenes gave the application several states with different needs. Using keys for flight controls kept input separate from drawing while leaving the mouse available for selecting points on the map.

**8. Can you complete a route by landing at the selected arrival point?**

Yes. The picker stores the arrival and the simulator carries it in `FlightView`. `completed-landing?` requires a transition from airborne to a safe ground roll, and `at-destination?` converts the local position to longitude/latitude and calls `has-aircraft-arrived?` with a 500 m radius. Then `start-completion` shows fireworks and plays music. Flying over the arrival without landing does not count.

**9. What features from the proposal are still missing?**

Draggable cockpit controls, flight pause/resume, typing destination coordinates, a destination marker on the cockpit map, terrain collision, and stall or terrain audio alerts. Crash and arrival audio play instead. The stall effect is part of the flight equations.

**10. How would you start it on the TA’s laptop?**

Use the full desktop Racket installation with the `sludges` package. Open `source/launcher.rkt` in DrRacket and click Run. Turn off **Enable tracing** in the language details first. Network access is useful for the map. The instruments and flight model are available while tiles load. [User guide](Felix_Lorenzo_PF1_User.md)

## Program structure, data types, and Racket design

**11. What is the entry point and what makes it interactive?**

`source/launcher.rkt` owns one fullscreen `big-bang`. It registers tick, draw, keyboard, mouse, and initial-size handlers, most of them defined in `simulator.rkt` so `test.rkt` can test them. The result from an update handler becomes the world for the next event. [Launcher](../source/launcher.rkt)

**12. What is a `SimulatorWorld`?**

It is either a `Menu` or a `FlightScene`. A `FlightScene` is a `FlightView`, a `Crash` or a `Completion`. The launcher dispatches with `menu?`, then the flight scenes dispatch with `crash?` and `completion?`.

**13. Why make menu, flight, and crash separate types?**

Each state needs different data and responds to different events. The menu needs route selection and viewport geometry. A live flight needs physics, weather, and map state. A crash or completion needs a frozen image and time. Separate structures make the fields for each state explicit.

**14. What is the difference between `Aircraft` and `Airframe`?**

`Aircraft` is a changing snapshot with position, altitude, airspeed, heading, pitch, roll, vertical speed, and throttle. `Airframe` stores the preset parameters such as mass, maximum thrust, wing area, and aerodynamic coefficients. `step-aircraft` combines the two. [Model](../source/model.rkt)

**15. What are the coordinate and unit conventions?**

`Position` uses metres east and north of departure. `DegreeCoordinate` holds longitude first and latitude second. Flight state uses metres, metres per second, and degrees. Heading is clockwise from north. Throttle is an integer from 0 to 100. Physics helpers convert angles to radians for trigonometry.

**16. What else is stored in `FlightView`?**

The airframe, viewport width and height, grounded flag, both route endpoints, a map request and map image, cloud state, and windshield state. `with-flight-state` replaces the changing flight values while carrying the other fields forward. [Flight state](../source/main.rkt)

**17. What happens from a menu click to the first flight frame?**

The mouse handler routes a button press to `select-menu-point`. It uses the panel bounds to turn the click into tile fractions, and the picker stores the selected coordinate. A number key goes through `airframe-for-key` and `initial-route-flight-view`. The aircraft starts parked at local position zero with the selected departure as its geographic reference.

**18. Trace one W key press.**

`control-flight-scene` routes the key to `control-flight`. In `controls.rkt`, `handle-key` calls `set-throttle`, which adds five percentage points and bounds throttle to 0–100. `with-controls` constructs the updated aircraft. The next physics step uses its new thrust setting. [Controls](../source/controls.rkt)

**19. What does the tick handler do during normal flight?**

`tick-simulator` dispatches to `advance-flight-scene`. `advance-flight` selects ground or airborne physics and advances the weather state. After that, the scene enters the crash state, enters the completion state, or calls `update-terrain!` (a no-op) and updates the map.

**20. Why separate input, update, and draw?**

Input records the controls. The tick advances the simulation even when the player presses nothing. Drawing reads the resulting state and makes an image. This separation makes it possible to test the same flight step with a constructed aircraft and no interactive input.

**21. Where is mutation used, and why?**

Flight and control handlers generally return new structures. The cockpit map downloader has a result box so a background worker can publish an image; `update-flight-map` documents it as modified state. The menu stores plain promises and reads them only after `promise-forced?`. There is no `set!` anywhere.

**22. Which higher-order functions should we be able to explain?**

`map` advances each cloud or raindrop and `filter` keeps the ones still visible (`cloud-animation-tick`, `windshield-tick`). `foldr` layers clouds or droplets onto an image one at a time (`draw-cloud-layer`, `draw-windshield-and-drop`), and `foldl` composes the menu flybys. `build-list` creates the initial raindrops. Be able to say what the function receives, what each item contributes, and what the final list or accumulator contains.

**23. Give a recursion example and its termination argument.**

`simulate` in `test.rkt` steps an aircraft a given number of ticks: it returns the aircraft when `ticks` is 0, otherwise it calls itself with one physics step applied and `(sub1 ticks)`. Termination: `ticks` is a non-negative integer that decreases by one on each call. Most other repetition in the program uses `map`, `filter` and folds instead of hand-written recursion.

**24. Show the design recipe on one function.**

Use `calculate-thrust`. Its signature takes an `Airframe` and a `Throttle` and returns a number. Its purpose states the result is thrust, the example shows that 50% gives half maximum thrust, and the template refers to the airframe field and throttle. The body calculates that relationship and `test.rkt` exercises it.

**25. What do the libraries do, and what did the team implement?**

`2htdp/universe` provides the event loop. `2htdp/image` places, rotates, and combines images. `sludges` provides signatures and typed data definitions. The project implements the world transitions, flight equations, coordinate conversion, instrument behavior, weather, and landing rule. The sandbox also implements mesh geometry, camera projection, and depth ordering and uses Racket drawing routines to paint polygons.

**26. Where would you improve the code style?**

Honest examples: `launcher-menu.rkt` uses `list-ref` with fixed indexes for the flybys, `mapping.rkt` repeats numbers like `111320` and `85.051128` instead of naming them. The audio functions and `download-map` have no tests because their only job is a side effect. A success we fixed: identifiers and file names now use kebab-case. Another existing success is `with-controls`, which avoids repeating the aircraft constructor in each setter.

## Flight physics, takeoff, and touchdown

**27. What forces are modelled?**

Thrust, drag, lift, and weight. Thrust is maximum thrust times throttle divided by 100. Lift is `0.5 × air density × speed² × wing area × lift coefficient`. Drag includes a zero-lift term and an induced term proportional to the lift coefficient squared. The force components yield accelerations after dividing by mass, and vertical acceleration includes gravity.

**28. What is the difference between pitch, flight-path angle, and angle of attack?**

Pitch is where the nose points. The flight-path angle comes from the velocity components. Angle of attack is pitch minus flight-path angle, wrapped over a full turn. For example, an 8° pitch and a 3° upward flight path give a 5° angle of attack.

**29. How does the stall model work?**

Inside the critical angle the lift coefficient is linear in angle of attack. At either signed limit it uses the value at the limit and fades that value over another 15°. The stall predicate checks the magnitude of angle of attack. Speed still affects lift through the speed-squared factor.

**30. Why can banking turn the plane and reduce climb?**

Banking tilts lift. The lateral component, proportional to `lift × sin(roll)`, changes heading. The vertical lift component uses `cos(roll)`, so less of the lift supports the aircraft as bank increases. The code divides lateral lift by mass and horizontal speed to get a turn rate.

**31. Why suppress turns below a horizontal speed of 1 m/s?**

Horizontal speed is in the denominator of the turn-rate formula. At very low speed the result would be unstable, so `calculate-turn-rate` returns zero below the cutoff. Ground controls also keep the wings level.

**32. What is total airspeed versus horizontal and vertical speed?**

The model stores airspeed and signed vertical speed. Horizontal speed comes from the square root of airspeed squared minus vertical speed squared, bounded at zero inside the root. A total speed of 5 m/s and vertical speed of 3 m/s give 4 m/s horizontally.

**33. How does a tick turn forces into a new position?**

The step evaluates forces using the old state, updates horizontal and vertical speed with acceleration times `dt`, then uses the updated speeds to move and change altitude. This is a semi-implicit Euler step. The program uses `dt = 1/30` second.

**34. Why do east and north use sine and cosine in that order?**

Heading is measured from north. At 0°, sine is zero and cosine is one, so all horizontal movement is north. At 90°, the east component gets the whole horizontal movement. `update-position` also stores the new heading alongside the coordinates.

**35. Is 30 Hz the same as 30 frames per second?**

The fixed timestep is 1/30 second and `big-bang` requests that tick interval. A slow frame or event loop can reduce the observed rate. The crash animation chooses its frame from wall-clock elapsed time, so it can catch up visually.

**36. What exact conditions permit takeoff?**

The ground step first computes a candidate using the flight equations. It accepts liftoff when the normalized pitch lies strictly between 0° and 90° and the candidate altitude is positive. Otherwise, `constrain-to-ground` resets altitude and vertical speed to zero and preserves horizontal motion.

**37. How is a safe touchdown detected?**

The code checks the physics result after the step. If the aircraft was airborne and the new altitude is at or below zero, `safe-touchdown?` requires all three: vertical speed in `[-5, 0]` m/s, pitch in `[-10, 15]` degrees, and absolute bank at most 15 degrees. All endpoints are included, and attitudes are first normalized with `signed-angle`. A reading of exactly −5 m/s on the contact step is safe.

**38. Does a 20° bank automatically cause a crash?**

Yes: 20° is outside the ±15° bank limit, so touching down with it is unsafe and starts the crash scene, however gentle the descent. On a safe touchdown the simulation resets altitude, pitch, roll, and vertical speed to zero while retaining horizontal motion.

**39. How can the plane take off again after landing?**

A successful touchdown returns a grounded `FlightView`. The following tick uses the ground-roll step again. The aircraft still has horizontal speed and its control state, so a new nose-up input can lead to another liftoff.

**40. What does the crash state store, and why is the picture frozen?**

It stores the aircraft from the impact step, a cockpit image drawn from the preceding flight state, and animation timing. The image preserves the view for shaking, flashes, and the fade. The transition starts the crash sound once. Later ticks update the animation rather than stepping the aircraft.

**41. How realistic is the physics?**

It uses a simplified force model with constant air density, illustrative coefficients, fixed timesteps, and flat-ground contact. It demonstrates the effect of changing controls and aircraft parameters. It leaves wind, changing air density, landing gear detail, runway geometry, and terrain collisions outside the model.

## Route selection, raster map, and cockpit drawing

**42. How does the route picker turn a click into a geographic position?**

The click has a position in the window. The menu subtracts the route panel’s top-left corner and divides by the panel side length to get fractions across and down the displayed tile. `tile-and-remainder->deg-coord` uses those fractions, the tile indices, and zoom to invert Web Mercator. [Map picker](../source/map-point-picker.rkt)

**43. How does flight position become longitude and latitude?**

`distance->degree-coord` converts the local metre offset and adds it to departure. Latitude uses 111,320 m per degree; longitude divides by `111320 × cos(departure latitude)`, because meridians get closer together away from the equator. It is a local approximation suited to short routes. [Mapping](../source/mapping.rkt)

**44. What is Web Mercator doing?**

It projects longitude and latitude onto a tile grid with `2^zoom` columns and rows. Longitude wraps, and latitude is clamped near ±85.051128° because the projection stretches toward the poles. The grid’s vertical coordinate increases southward.

**45. What is the difference between a tile index and the marker’s pixel position?**

The integer parts choose which tile to fetch. The fractions locate the aircraft inside that tile. On a 256 px tile, fractions `0.25` and `0.75` mean `(64, 192)` pixels. The marker is rotated by the aircraft’s heading with the sign adjusted for the image rotation convention.

**46. How is the cockpit map zoom chosen?**

`altitude->zoom` targets a tile width of roughly twice the altitude, with a small minimum width at ground level. It uses the approximate circumference at the default map latitude and clamps the result to zoom 0–19. Higher altitude generally gives a lower zoom and a wider map.

**47. Why does a slow tile server not freeze the simulation?**

The raster tile is requested in a background promise. A request carries the tile URL and a place to put the completed image. The draw path can use a placeholder while it waits. The flight map checks that the result belongs to the current location and zoom before displaying it.

**48. What happens when the aircraft crosses a tile boundary?**

The new coordinate gives a new tile URL. Once the previous request has finished, the flight updater can start a request for the new tile. The same projection gives the updated fractional position for the marker.

**49. Does zooming or panning change the departure or arrival?**

It changes the shared map view. A click in the appropriate panel changes that stored endpoint. The marker is drawn in the panel when its saved coordinate lies on the displayed tile.

**50. How do the instruments agree with each other?**

`render-cockpit-over` draws them from the same aircraft snapshot. The compass uses heading, and the artificial horizon uses pitch and roll. The instrument layer converts airspeed to knots, altitude to feet, and vertical speed to feet per minute. [Cockpit drawing](../source/render.rkt)

**51. What is the order of the image layers?**

The sky and clouds form the background (`render-terrain` passes it through unchanged). Rain streaks go over the outdoor image, followed by glass droplets, trails, and wipers. The frame, instruments, and map sit over the completed windshield. The whole cockpit is scaled and centred in the viewport.

**52. How are clouds animated?**

The cloud state holds cloud instances and a waiting time. Each active tick advances their ages and removes the ones that left the scene. After a wait it creates another group. The drawing code uses age to vary the position and appearance. The live flight advances clouds while airborne.

**53. What does pressing V really change?**

It toggles the wiper switch in `Windshield`. Later ticks move the blades and remove the droplets they touch (`wipe-drops`). Switching off lets the blades complete their sweep and park. Aircraft throttle and flight controls are unaffected. [Windshield](../source/windshield-rain.rkt)

## Sandbox terrain and the renderer (not in the submission)

Background only, in case the TA asks how the project evolved. These answers describe the experimental checkout and were not re-checked on 9 December.

**54. What data actually reaches the windshield?**

The current sandbox uses Mapzen Terrarium elevation PNGs. Each image yields a height grid. The code makes a coloured surface from those heights. OpenStreetMap still supplies the separate raster map. Earlier sandbox versions experimented with drawing vector water, roads, and runways.

**55. How is a height encoded in a Terrarium PNG?**

The height in metres is `256 × red + green + blue/256 − 32768`. RGB `(128, 100, 128)` decodes to 100.5 m. The decoder expects a 256 × 256 image and samples a 17 × 17 grid for the current mesh resolution. [Terrain data](../source/terrain-data.rkt)

**56. How does the loader choose and manage tiles?**

It requests the departure tile and a square around the aircraft at zoom 12. The current radius of four gives up to 81 nearby tiles. One elevation request runs at a time, failed requests get a retry deadline, and update calls drop entries outside the requested set. Decoded tiles are kept in memory for the current scene. [Tile selection](../source/terrain.rkt)

**57. How do elevation samples become triangles?**

With 16 cells per side there are 289 shared vertices and 512 triangles per tile. Each cell is split into two triangles. The faces refer to indices in the shared vertex vector, so adjoining faces reuse their corners. The colour comes from average elevation and a simple slope adjustment.

**58. Why can tile boundaries have seams, and how do you address them?**

An image ends at pixel 255, while the next tile starts at the mathematical boundary. If each mesh chooses its own end sample, their heights can disagree. `corner-height` prefers a consistent neighbour’s first sample and falls back when it is unavailable. Adjacent loaded meshes can then use the same height.

**59. Where does the camera’s altitude come from?**

The sandbox interpolates the departure height from the mesh and saves it as the reference. The eye is at that elevation plus simulation altitude plus a 2 m eye offset. East and north are local to the aircraft. If the departure elevation has not loaded, the windshield shows its background.

**60. How does a 3D point become a 2D pixel?**

The engine translates relative to the eye and applies heading, pitch, and roll. It clips geometry against the 3 m near plane, then divides horizontal and vertical displacement by forward depth. With a 300 px focal length and centre at `(480, 140)`, a point 10 m right and 100 m ahead at eye height appears at `(510, 140)`. [Render engine](../source/render-engine.rkt)

**61. Why clip before projecting?**

The projection divides by depth. Points behind or too near the eye can produce invalid or extreme results. A triangle entirely behind the near plane is discarded. A crossing triangle gets intersection points on the plane and can become a four-corner polygon.

**62. How does a near hill cover a far hill?**

The engine sorts projected pieces by average depth and paints the far pieces first. Near pieces cover them. This painter’s algorithm can get the order wrong where large polygons span different depths or intersect. It uses polygon order to approximate visibility.

**63. What runs in parallel, and what would you optimize next?**

Mesh jobs can transform vertices, clip faces, and calculate haze in parallel. The caller still builds the meshes, sorts projected faces, and draws into one bitmap. I would test rejecting whole tiles outside the camera view before mesh construction. Radius and worker count are simpler controls. The current sandbox uses 16 render workers. A completely loaded 81-tile view can supply 41,472 faces before clipping.

**64. Can the aircraft hit one of the visible hills?**

The elevation mesh supplies scenery. The landing and crash checks use simulation altitude zero, even where the actual landscape is a hill. A future terrain collision model would need a surface height under the aircraft and a consistent reference for both aircraft altitude and ground elevation.

## Tests, debugging, and follow-up questions

**65. How do you run the tests, and how should you report the result?**

Use `raco test source/test.rkt` from the project root in a desktop session; it reports "All 577 tests passed!". Report the test output, including failures, for the exact checkout you are demonstrating. A successful shell exit does not by itself prove every check passed. [Test suite](../source/test.rkt)

**66. Why use `check-expect`, `check-within`, and `check-random`?**

Use `check-expect` for exact results such as a Boolean, structure, or a known fixture image. Use `check-within` for calculations involving rounding or trigonometry. Use `check-random` when both sides compare expressions that take the same random choices, such as weather initialization.

**67. Show a test you can work out without running the program.**

At 50% throttle, thrust is half the selected airframe’s maximum. A second example is horizontal speed with a 5 m/s total and 3 m/s vertical component. By the Pythagorean relationship, horizontal speed is 4 m/s. Explain where the expected value came from.

**68. Which edge cases are worth showing?**

Use throttle at its bounds, heading wrapping near 0° and 360°, zero speed in the flight-path or turn calculation, projection near the date line and poles, and a touchdown at or just below the descent limit. For the sandbox renderer, show a face crossing the near plane.

**69. How did you test the map without depending on the internet?**

The tests insert a locally generated 256 × 256 tile and known route points. They can examine click conversion, marker placement, view movement, zoom, and the resulting image without requiring a live server response. A demo with current network access checks the separate download path.

**70. How do the touchdown tests reflect the rule?**

Be ready to show them in `test.rkt` (around lines 1245–1325): `safe-touchdown?` is checked across vertical-speed, pitch and bank values, and `completed-landing?` is checked for a near landing (completes), a far landing, staying in the air, staying parked, a hard touchdown and a banked touchdown (none complete).

**71. Does any test fail?**

No. On 9 December all 577 checks in `test.rkt` passed, plus the 11 local examples in `windshield-rain.rkt` and 8 in `map-point-picker.rkt`. An earlier version had two failing touchdown expectations; be ready to say how the team resolved them.

**72. Is there a known numerical problem?**

The experimental test plane (key 9) uses extreme parameters and has a documented numerical-instability issue; the user guide recommends the other eight aircraft.

**73. (Sandbox) What did you verify about parallel rendering?**

The test suite compares serial and parallel lists of projected pieces for a small fixed scene, including faces at equal depth, and repeats the parallel run. It checks output and order. A frame-rate claim would need separate measurement with representative terrain and camera angles.

**74. What would you show if the Wi-Fi or sound failed during the demo?**

Start with the default route, use the instruments, and show takeoff and a control response. The fixture tests let you explain the map. If audio fails, the crash still has its own visual state. Mention what the live session actually demonstrated.

**75. Where would you look first if the aircraft marker appeared in the wrong place?**

Check the reference departure and the coordinate order. Then compare the tile address and pixel remainder for the same longitude, latitude, and zoom. A known click position and a fixture tile make projection errors easier to separate from panel-layout errors.

**76. (Sandbox) Where would you look if the map worked but no terrain appeared?**

Check whether the departure elevation tile loaded and whether `departure-height` has a numeric result. The raster map and elevation downloads are separate. Once the camera has an elevation reference, check how many nearby meshes have loaded and whether camera clipping hides them.

**77. What would you improve if you had one more week?**

Proposal-aligned next features: draw the destination and a distance-to-go readout on the cockpit map, and add terrain collision or stall/terrain audio warnings. On the code side: named constants for the mapping numbers and replacing the fixed `list-ref` indexes.

**78. What sources and AI assistance should you be ready to explain?**

Credit OpenStreetMap for raster map data (and Mapzen/AWS for the sandbox elevation, if asked). The submitted README declares each member's tools: Lorenzo used ChatGPT and Codex, Edoardo used Claude and ChatGPT, and Leonida used ChatGPT. Each of you should be able to say what you used it for and explain the resulting code without it. [Project guide, AI policy](Project%20guide.pdf#page=10)
