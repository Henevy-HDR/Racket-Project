;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname test) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #t ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: test.rkt
; Date: 12 Nov
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: runs the flight simulator's existing checks.


(require racket/private/reqprov)
(require (only-in rackunit require/expose))
(require 2htdp/image)
(require racket/promise)
(require (only-in racket/base getenv displayln))
(require "model.rkt")
(require "physics.rkt")
(require "controls.rkt")
(require "cockpit-instruments.rkt")
(require "render.rkt")
(require "cloud_animations.rkt")
(require "windshield_rain.rkt")
(require "crash.rkt")
(require "launcher-menu.rkt")
(require (only-in "map_point_picker.rkt"
                  pick-points-takeoff pick-points-landing))
(require "mapping.rkt")
(require/expose "mapping.rkt" (get-url load-tile-from-url airplane_marker distance-to-point))
(require/expose "map_point_picker.rkt"
  (make-pick-points tile_and_remainder->deg_coord handle-mouse
   move-view shift_point change-editing-point))
(require (rename-in "main.rkt" [DT FLIGHT-DT]))

;; Import the private definitions used directly by the original checks.
(require/expose "physics.rkt"
  (GRAVITY AIR-DENSITY STALL-FADE-WIDTH
   calculate-thrust calculate-drag calculate-induced-drag calculate-total-drag
   calculate-lift calculate-angle-of-attack stalled? calculate-lift-coefficient
   degrees-to-radians radians-to-degrees normalize-heading
   calculate-horizontal-speed calculate-flight-path-angle calculate-acceleration
   calculate-horizontal-acceleration calculate-vertical-acceleration calculate-turn-rate
   update-airspeed update-vertical-speed update-altitude update-heading update-position))

(require/expose "cockpit-instruments.rkt"
  (wheel display-number limit-to heading-text
   throttle-handle throttle-detail-color throttle-base
   compass-hub compass-needle compass-detail-color compass-base
   altimeter-hub altimeter-needle altimeter-detail-color altimeter-base
   airspeed-hub airspeed-needle airspeed-detail-color airspeed-base
   vertical-speed-hub vertical-speed-needle vertical-speed-detail-color vertical-speed-base
   horizon-detail-color horizon-aircraft horizon-window-outline horizon-landscape
   horizon-window horizon-base horizon-ground-color horizon-sky-color
   WHEEL THROTTLE COMPASS ALTIMETER AIRSPEED VERTICAL-SPEED HORIZON
   throttle compass altimeter airspeed vertical-speed horizon cockpit))

(require/expose "cloud_animations.rkt"
  (make-moving-cloud moving-cloud-age moving-cloud-x cloud-scale-at
   make-cloud-group advance-cloud make-cloud-world))

(require/expose "windshield_rain.rkt"
  (make-windshield windshield-beads wiper-angle
   make-raindrop advance-drop drop-visible? wipe-drops))

(require/expose "crash.rkt"
  (crash-cockpit crash-started-at crash-tick GAME-OVER-TICK))

(require/expose "launcher-menu.rkt"
  (make-menu menu-tick menu-size menu-foreground menu-departure-download menu-arrival-download))

(require/expose "main.rkt"
  (INITIAL-POSITION make-flight-view flight-view-grounded?
   make-tile-request flight-view-glass flight-view-clouds
   with-flight-state safe-touchdown? at-destination? completed-landing?))



;; Additional private helpers used by the PF1 design-recipe tests.
(require "completion.rkt")
(require/expose "completion.rkt" (completion-tick completion-cockpit COMPLETION-END
                                   fade make-firework draw-firework))
(require/expose "cloud_animations.rkt" (choose-cloud-kind choose-cloud-side random-cloud-wait
                                         random-cloud-group cloud-progress cloud-exit-progress
                                         cloud-active? moving-cloud-image cloud cloud-defined
                                         canvas canvas-width canvas-height draw-one-cloud))
(require/expose "launcher-menu.rkt" (make-menu-option make-route-square make-flyby OPTION-WIDTH OPTION-HEIGHT
                                      route-square-contains? render-option place-flyby))
(require/expose "crash.rkt" (make-burst paint-burst))
(require (only-in "terrain.rkt" update-terrain! render-terrain terrain-ready?))

(require/expose "controls.rkt" (with-controls))
(require/expose "cockpit-instruments.rkt" (angle-within-turn))
(require/expose "main.rkt" (signed-angle))
(require/expose "launcher-menu.rkt" (option-position menu-route-square render-route-tile
                                      menu-download with-menu-map ensure-download same-map-view?
                                      menu-foreground-at-size))
(require/expose "windshield_rain.rkt" (wiped-by? wipers-moving? draw-wipers))
(require/expose "crash.rkt" (paint-flames flame-shape))

;; Added for the examples copied from windshield_rain.rkt.
(require/expose "windshield_rain.rkt"
  (new-drop draw-one-drop draw-one-wiper drop-image wiper-image rain-streak))

;; Added for the examples copied from cloud_animations.rkt.
(require/expose "cloud_animations.rkt" (end-age min-wait max-wait day-canvas))

;; PHYSICS ENGINE (physics.rkt)

;; Force calculations

(check-within (calculate-thrust BOEING-737 0) 0 0.001)
(check-within (calculate-thrust BOEING-737 50)
              (/ (airframe-max-thrust BOEING-737) 2) 0.001)
(check-within (calculate-thrust BOEING-737 100)
              (airframe-max-thrust BOEING-737) 0.001)
(check-within (calculate-thrust CESSNA-172 100)
              (airframe-max-thrust CESSNA-172) 0.001)
(check-expect (> (calculate-thrust BOEING-737 100)
                 (calculate-thrust CESSNA-172 100))
              #true)

(check-within (calculate-drag BOEING-737 0) 0 0.001)
(check-within (calculate-drag BOEING-737 10)
              (* 1/2 AIR-DENSITY (airframe-drag-coefficient BOEING-737)
                 (airframe-wing-area BOEING-737) 100)
              0.001)
(check-within (calculate-drag BOEING-737 20)
              (* 4 (calculate-drag BOEING-737 10)) 0.001)
(check-expect (< (calculate-drag CESSNA-172 50)
                 (calculate-drag BOEING-737 50))
              #true)

(check-within (calculate-induced-drag BOEING-737 0 0.5) 0 0.001)
(check-within (calculate-induced-drag BOEING-737 10 0) 0 0.001)
(check-within (calculate-induced-drag BOEING-737 20 0.5)
              (* 4 (calculate-induced-drag BOEING-737 10 0.5)) 0.001)
(check-within (calculate-induced-drag SR-71 10 0.5)
              (* 0.5 AIR-DENSITY 167 100 0.23 0.25) 0.001)

(check-within (calculate-total-drag BOEING-737 0 0.5) 0 0.001)
(check-within (calculate-total-drag BOEING-737 10 0)
              (calculate-drag BOEING-737 10) 0.001)
(check-within (calculate-total-drag CESSNA-172 30 0.4)
              (+ (calculate-drag CESSNA-172 30)
                 (calculate-induced-drag CESSNA-172 30 0.4))
              0.001)

(check-within (calculate-lift BOEING-737 0 0.5) 0 0.001)
(check-within (calculate-lift BOEING-737 10 0.5)
              (* 1/2 AIR-DENSITY (airframe-wing-area BOEING-737) 100 0.5)
              0.001)
(check-within (calculate-lift BOEING-737 20 0.5)
              (* 4 (calculate-lift BOEING-737 10 0.5)) 0.001)
(check-within (calculate-lift BOEING-737 10 0) 0 0.001)
(check-expect (< (calculate-lift CESSNA-172 10 0.5)
                 (calculate-lift BOEING-737 10 0.5))
              #true)

(check-within (calculate-angle-of-attack 0.2 0.1) 0.1 0.001)
(check-within (calculate-angle-of-attack (+ (* 2 pi) 0.2) 0.1) 0.1 0.001)
(check-within (calculate-angle-of-attack (- 0.2 (* 2 pi)) 0.1) 0.1 0.001)

(check-expect (stalled? BOEING-737 0) #false)
(check-expect (stalled? BOEING-737 (airframe-critical-aoa BOEING-737)) #true)
(check-expect (stalled? BOEING-737 (- (airframe-critical-aoa BOEING-737))) #true)
;; 17 degrees stalls the Boeing 737 (15) but not the SR-71 (18).
(check-expect (stalled? BOEING-737 (/ (* 17 pi) 180)) #true)
(check-expect (stalled? SR-71 (/ (* 17 pi) 180)) #false)

(check-within (calculate-lift-coefficient BOEING-737 0)
              (airframe-zero-aoa-lift BOEING-737) 0.001)
(check-within (calculate-lift-coefficient BOEING-737 0.1)
              (+ (airframe-zero-aoa-lift BOEING-737)
                 (* (airframe-lift-slope BOEING-737) 0.1))
              0.001)
(check-within (calculate-lift-coefficient
               BOEING-737 (+ (airframe-critical-aoa BOEING-737) STALL-FADE-WIDTH))
              0 0.001)
(check-within (calculate-lift-coefficient CESSNA-172 0)
              (airframe-zero-aoa-lift CESSNA-172) 0.001)

;; Motion and state updates

(check-within (degrees-to-radians 180) pi 0.001)
(check-within (degrees-to-radians 90) (/ pi 2) 0.001)

(check-within (radians-to-degrees pi) 180 0.001)

(check-within (normalize-heading 370) 10 0.001)
(check-within (normalize-heading -90) 270 0.001)
(check-within (normalize-heading 360) 0 0.001)

(check-within (calculate-horizontal-speed 5 3) 4 0.001)
(check-within (calculate-horizontal-speed 10 0) 10 0.001)
(check-within (calculate-horizontal-speed 5 5) 0 0.001)

(check-within (calculate-flight-path-angle 10 0) 0 0.001)
(check-within (calculate-flight-path-angle 10 10) (/ pi 2) 0.001)
(check-within (calculate-flight-path-angle 10 -10) (- (/ pi 2)) 0.001)

(check-within (calculate-acceleration BOEING-737 100000 0)
              (/ 100000 (airframe-mass BOEING-737)) 0.001)
(check-within (calculate-acceleration BOEING-737 100000 100000) 0 0.001)
(check-within (calculate-acceleration BOEING-737 50000 100000)
              (/ -50000 (airframe-mass BOEING-737)) 0.001)
;; The same force accelerates a lighter plane more.
(check-within (calculate-acceleration CESSNA-172 1111 0) 1 0.001)

(check-within (calculate-horizontal-acceleration BOEING-737 100000 50000 0 0 0 0)
              (/ 50000 (airframe-mass BOEING-737)) 0.001)
(check-within (calculate-horizontal-acceleration BOEING-737 0 0 0 0 0 0) 0 0.001)
(check-within (calculate-horizontal-acceleration CESSNA-172 2222 1111 0 0 0 0)
              1 0.001)

(check-within (calculate-vertical-acceleration BOEING-737 0 0 0 0 0 0)
              (- GRAVITY) 0.001)
(check-within (calculate-vertical-acceleration
               BOEING-737 0 0 (* (airframe-mass BOEING-737) GRAVITY) 0 0 0)
              0 0.001)
;; Lift equal to weight holds level flight for any plane type.
(check-within (calculate-vertical-acceleration
               SR-71 0 0 (* (airframe-mass SR-71) GRAVITY) 0 0 0)
              0 0.001)

(check-within (calculate-turn-rate BOEING-737 100 100000 0) 0 0.001)
(check-expect (> (calculate-turn-rate BOEING-737 100 100000 0.2) 0) #true)
(check-within (calculate-turn-rate BOEING-737 0 100000 0.2) 0 0.001)
;; The same lift turns a lighter plane faster.
(check-expect (> (calculate-turn-rate CESSNA-172 100 100000 0.2)
                 (calculate-turn-rate BOEING-737 100 100000 0.2))
              #true)

(check-within (update-airspeed 50 2 0.5) 51 0.001)
(check-within (update-airspeed 50 -4 0.5) 48 0.001)
(check-within (update-airspeed 2 -5 1) 0 0.001)

(check-within (update-vertical-speed 5 -2 1) 3 0.001)
(check-within (update-vertical-speed 0 (- GRAVITY) 1)
              (- GRAVITY) 0.001)

(check-within (update-altitude 100 5 2) 110 0.001)
(check-within (update-altitude 100 -5 2) 90 0.001)

(check-within (update-heading 350 (/ pi 18) 2) 10 0.001)
(check-within (update-heading 30 0 1) 30 0.001)

(check-within (Position-x (update-position (make-Position 0 0 0) 10 0 1))
              0 0.001)
(check-within (Position-y (update-position (make-Position 0 0 0) 10 0 1))
              10 0.001)
(check-within (Position-x (update-position (make-Position 0 0 0) 10 90 1))
              10 0.001)
(check-within (Position-y (update-position (make-Position 0 0 0) 10 90 1))
              0 0.001)
(check-expect
 (Position-heading (update-position (make-Position 0 0 0) 10 90 1))
 90)

;; Aircraft physics steps

(check-within (aircraft-airspeed
               (step-aircraft BOEING-737 INITIAL-AIRCRAFT 0))
              (aircraft-airspeed INITIAL-AIRCRAFT) 0.001)
(check-within (aircraft-altitude
               (step-aircraft BOEING-737 INITIAL-AIRCRAFT 0))
              (aircraft-altitude INITIAL-AIRCRAFT) 0.001)
(check-within (aircraft-heading
               (step-aircraft BOEING-737 INITIAL-AIRCRAFT 0))
              (aircraft-heading INITIAL-AIRCRAFT) 0.001)
(check-expect (aircraft-pitch (step-aircraft BOEING-737 INITIAL-AIRCRAFT 0.1))
              (aircraft-pitch INITIAL-AIRCRAFT))
(check-expect (aircraft-roll (step-aircraft BOEING-737 INITIAL-AIRCRAFT 0.1))
              (aircraft-roll INITIAL-AIRCRAFT))
(check-expect (aircraft-throttle (step-aircraft BOEING-737 INITIAL-AIRCRAFT 0.1))
              (aircraft-throttle INITIAL-AIRCRAFT))
(check-expect (> (Position-y (aircraft-position
                         (step-aircraft BOEING-737 INITIAL-AIRCRAFT 0.1))) 0)
              #true)
(check-expect
 (< (aircraft-vspeed
     (step-aircraft
      BOEING-737
      (make-aircraft (make-Position 0 0 0) 1000 0 0 0 0 0 0) 0.1)) 0)
 #true)
(check-expect
 (> (aircraft-heading
     (step-aircraft
      BOEING-737
      (make-aircraft (make-Position 0 0 0) 1000 140 0 0 20 0 50) 0.1)) 0)
 #true)
;; Different plane types produce different motion from the same state.
(check-expect
 (= (aircraft-airspeed (step-aircraft BOEING-737 INITIAL-AIRCRAFT 0.1))
    (aircraft-airspeed (step-aircraft SR-71 INITIAL-AIRCRAFT 0.1)))
 #false)

(define PARKED-CESSNA
  (make-aircraft (make-Position 0 0 0) 0 0 0 0 0 0 0))
(define LIFTOFF-CESSNA
  (make-aircraft (make-Position 0 0 0) 0 42 0 8 0 0 100))
(check-within (step-ground-aircraft CESSNA-172 PARKED-CESSNA 1/30)
              PARKED-CESSNA 0.000001)
(check-expect (> (aircraft-altitude (step-ground-aircraft CESSNA-172 LIFTOFF-CESSNA 1/30)) 0)
              #true)
(check-within (step-ground-aircraft CESSNA-172 LIFTOFF-CESSNA 1/30)
              (step-aircraft CESSNA-172 LIFTOFF-CESSNA 1/30) 0.000001)

;; FLIGHT SIMULATION

; 1. TEST CONFIGURATION

(define DT (/ 1 30))

(: test-plane (Number Number Throttle -> Aircraft))
;; Creates an aircraft with the specified pitch, roll and throttle.
(define (test-plane pitch roll throttle)
  (make-aircraft (make-Position 0 0 0)
                 1000 140 0
                 pitch roll 0 throttle))

(define START (test-plane 0 0 100))


; 2. SIMULATION FUNCTION

(: simulate (Airframe Aircraft Integer Number -> Aircraft))
;; Advances an aircraft of the given plane type by a number of ticks.
;; Assumes ticks is a non-negative integer.
;; Termination: ticks decreases by one on each call and stops at 0.
(define (simulate plane-type plane ticks dt)
  (if (= ticks 0)
      plane
      (simulate plane-type
                (step-aircraft plane-type plane dt)
                (sub1 ticks)
                dt)))


; 3. TEST SCENARIOS

; a. Engine power
(define FULL (simulate BOEING-737 START 30 DT))
(define HALF (simulate BOEING-737 (test-plane 0 0 50) 30 DT))
(define IDLE (simulate BOEING-737 (test-plane 0 0 0) 30 DT))

; b. Pitch and vertical motion
(define CLIMB (simulate BOEING-737 (test-plane 5 0 100) 30 DT))
(define DIVE (simulate BOEING-737 (test-plane -5 0 100) 30 DT))

; c. Banking
(define RIGHT (simulate BOEING-737 (test-plane 0 15 50) 30 DT))
(define LEFT (simulate BOEING-737 (test-plane 0 -15 50) 30 DT))

; d. Stall
(define SHALLOW
  (step-aircraft BOEING-737 (test-plane 5 0 100) DT))

(define STALLED
  (step-aircraft BOEING-737 (test-plane 30 0 100) DT))

; e. Free fall
(define STOPPED
  (make-aircraft (make-Position 0 0 0)
                 1000 0 0 0 45 0 0))

(define FALLING (step-aircraft BOEING-737 STOPPED DT))

; f. Heading wraparound
(define WRAP
  (simulate
   BOEING-737
   (make-aircraft (make-Position 0 0 359)
                  1000 140 359 0 45 0 50)
   30 DT))

; g. Eastward flight
(define EAST
  (simulate
   BOEING-737
   (make-aircraft (make-Position 0 0 90)
                  1000 140 90 0 0 0 100)
   30 DT))


; 4. ADVANCED PHYSICS TESTS

; a. Simulation consistency

(check-within (simulate BOEING-737 START 0 DT)
              START 0.000001)

(check-within (simulate BOEING-737 START 1 DT)
              (step-aircraft BOEING-737 START DT)
              0.000001)

(check-within (simulate BOEING-737 START 30 DT)
              (simulate BOEING-737 (simulate BOEING-737 START 10 DT) 20 DT)
              0.000001)


; b. Throttle response

(check-expect
 (> (aircraft-airspeed FULL)
    (aircraft-airspeed HALF))
 #true)

(check-expect
 (> (aircraft-airspeed HALF)
    (aircraft-airspeed IDLE))
 #true)


; c. Climbing and diving

(check-expect
 (> (aircraft-altitude CLIMB)
    (aircraft-altitude FULL))
 #true)

(check-expect
 (< (aircraft-altitude DIVE)
    (aircraft-altitude FULL))
 #true)

(check-expect
 (> (aircraft-vspeed CLIMB) 0)
 #true)

(check-expect
 (< (aircraft-vspeed DIVE) 0)
 #true)


; d. Symmetrical banking

(check-expect (> (aircraft-heading RIGHT) 0) #true)
(check-expect (> (aircraft-heading LEFT) 350) #true)

(check-within
 (+ (aircraft-heading RIGHT)
    (aircraft-heading LEFT))
 360 0.001)

(check-within
 (+ (Position-x (aircraft-position RIGHT))
    (Position-x (aircraft-position LEFT)))
 0 0.001)

(check-within
 (aircraft-altitude RIGHT)
 (aircraft-altitude LEFT)
 0.001)

(check-within
 (aircraft-airspeed RIGHT)
 (aircraft-airspeed LEFT)
 0.001)


; e. Stall behavior

(check-expect
 (> (aircraft-vspeed SHALLOW)
    (aircraft-vspeed STALLED))
 #true)


; f. Free fall from rest

(check-within
 (aircraft-vspeed FALLING)
 (- (* 9.80665 DT))
 0.001)

(check-within
 (aircraft-altitude FALLING)
 (- 1000 (* 9.80665 DT DT))
 0.001)

(check-expect (aircraft-heading FALLING) 0)


; g. Heading normalization

(check-expect
 (> (aircraft-heading WRAP) 0)
 #true)

(check-expect
 (< (aircraft-heading WRAP) 10)
 #true)


; h. Coordinate system

(check-within
 (Position-x (aircraft-position EAST))
 (Position-y (aircraft-position FULL))
 0.001)

(check-within
 (Position-y (aircraft-position EAST))
 0 0.001)


; i. Numerical timestep convergence

(define COARSE (simulate BOEING-737 START 30 (/ 1 30)))
(define FINE (simulate BOEING-737 START 60 (/ 1 60)))

(check-within
 (aircraft-airspeed COARSE)
 (aircraft-airspeed FINE)
 0.01)

(check-within
 (aircraft-altitude COARSE)
 (aircraft-altitude FINE)
 0.05)

(check-within
 (Position-y (aircraft-position COARSE))
 (Position-y (aircraft-position FINE))
 0.1)


; j. Physical invariants

(: valid-motion? (Aircraft -> Boolean))
;; Checks velocity, heading and Position consistency constraints.
(define (valid-motion? plane)
  (and (>= (aircraft-airspeed plane) 0)
       (Position? (aircraft-position plane))
       (= (Position-heading (aircraft-position plane))
          (aircraft-heading plane))
       (>= (aircraft-heading plane) 0)
       (< (aircraft-heading plane) 360)
       (<= (abs (aircraft-vspeed plane))
           (+ (aircraft-airspeed plane) 0.000001))))

(check-expect
 (andmap valid-motion?
         (list FULL HALF IDLE CLIMB DIVE
               RIGHT LEFT STALLED FALLING WRAP))
 #true)


; k. Plane types

(define PLANE-TYPES
  (list B2-SPIRIT BOEING-737 SPITFIRE CESSNA-172 QUICKSILVER-MX PIPER-CUB SR-71 X-2
        TEST-PLANE))

(: cruise-start (Airframe -> Aircraft))
;; Creates a level aircraft at 1000 m flying at the plane type's
;; cruise speed with half throttle.
(define (cruise-start plane-type)
  (make-aircraft (make-Position 0 0 0)
                 1000 (airframe-cruise-speed plane-type) 0
                 0 0 0 50))

(check-expect (aircraft-airspeed (cruise-start CESSNA-172))
              (airframe-cruise-speed CESSNA-172))

(: holds-level? (Airframe -> Boolean))
;; Checks that a plane type started at its cruise speed stays roughly
;; level (within 20 m and 2 m/s vertical speed) for 10 seconds.
(define (holds-level? plane-type)
  (local
    [(define after (simulate plane-type (cruise-start plane-type) 300 DT))]
    (and (< (abs (- (aircraft-altitude after) 1000)) 20)
         (< (abs (aircraft-vspeed after)) 2))))

;; Every plane type flies (does not fall) at its own cruise speed.
(check-expect (andmap holds-level? PLANE-TYPES) #true)

;; Every plane type keeps the physical invariants.
(check-expect
 (andmap valid-motion?
         (map (lambda (plane-type)
                (simulate plane-type (cruise-start plane-type) 30 DT))
              PLANE-TYPES))
 #true)

;; The Cessna at airliner speed (140 m/s) has far too much lift and climbs.
(check-expect
 (> (aircraft-vspeed (simulate CESSNA-172 START 30 DT)) 5)
 #true)

;; The SR-71 (most thrust for its weight) gains more speed than the
;; Boeing 737 at full throttle.
(check-expect
 (> (- (aircraft-airspeed (simulate SR-71 (test-plane 0 0 100) 30 DT))
       (aircraft-airspeed (test-plane 0 0 100)))
    (- (aircraft-airspeed FULL)
       (aircraft-airspeed START)))
 #true)


; 5. RESULTS

(list
 (list "Full throttle speed" (aircraft-airspeed FULL))
 (list "Idle speed" (aircraft-airspeed IDLE))
 (list "Climb altitude" (aircraft-altitude CLIMB))
 (list "Dive altitude" (aircraft-altitude DIVE))
 (list "Right heading" (aircraft-heading RIGHT))
 (list "Left heading" (aircraft-heading LEFT))
 (list "Stalled vertical speed" (aircraft-vspeed STALLED)))

;; AIRCRAFT CONTROLS (controls.rkt)

;; Examples of each structured input type; nonzero fields expose accidental edits.
(define CONTROL-POSITION (make-Position 12 -34 123))
(define CONTROL-AIRCRAFT
  (make-aircraft CONTROL-POSITION 2345 123 123 7 -12 -4 45))

;; Full Aircraft comparisons verify that fields outside each control are preserved.
(check-expect
 (set-pitch CONTROL-AIRCRAFT 10)
 (make-aircraft CONTROL-POSITION 2345 123 123 10 -12 -4 45))
(check-expect
 (set-pitch CONTROL-AIRCRAFT 135)
 (make-aircraft CONTROL-POSITION 2345 123 123 135 -12 -4 45))
(check-expect
 (set-pitch CONTROL-AIRCRAFT -135)
 (make-aircraft CONTROL-POSITION 2345 123 123 -135 -12 -4 45))
(check-expect
 (set-roll CONTROL-AIRCRAFT 20)
 (make-aircraft CONTROL-POSITION 2345 123 123 7 20 -4 45))
(check-expect
 (set-roll CONTROL-AIRCRAFT 135)
 (make-aircraft CONTROL-POSITION 2345 123 123 7 135 -4 45))
(check-expect
 (set-roll CONTROL-AIRCRAFT -135)
 (make-aircraft CONTROL-POSITION 2345 123 123 7 -135 -4 45))
(check-expect
 (set-throttle CONTROL-AIRCRAFT 75)
 (make-aircraft CONTROL-POSITION 2345 123 123 7 -12 -4 75))
(check-expect
 (set-throttle CONTROL-AIRCRAFT 105)
 (make-aircraft CONTROL-POSITION 2345 123 123 7 -12 -4 100))
(check-expect
 (set-throttle CONTROL-AIRCRAFT -5)
 (make-aircraft CONTROL-POSITION 2345 123 123 7 -12 -4 0))

(check-expect
 (handle-key CONTROL-AIRCRAFT "up")
 (make-aircraft CONTROL-POSITION 2345 123 123 8 -12 -4 45))
(check-expect
 (handle-key CONTROL-AIRCRAFT "down")
 (make-aircraft CONTROL-POSITION 2345 123 123 6 -12 -4 45))
(check-expect
 (handle-key CONTROL-AIRCRAFT "left")
 (make-aircraft CONTROL-POSITION 2345 123 123 7 -14 -4 45))
(check-expect
 (handle-key CONTROL-AIRCRAFT "right")
 (make-aircraft CONTROL-POSITION 2345 123 123 7 -10 -4 45))
(check-expect
 (handle-key CONTROL-AIRCRAFT "w")
 (make-aircraft CONTROL-POSITION 2345 123 123 7 -12 -4 50))
(check-expect
 (handle-key CONTROL-AIRCRAFT "s")
 (make-aircraft CONTROL-POSITION 2345 123 123 7 -12 -4 40))
(check-expect
 (handle-key CONTROL-AIRCRAFT "W")
 (make-aircraft CONTROL-POSITION 2345 123 123 7 -12 -4 50))
(check-expect
 (handle-key CONTROL-AIRCRAFT "S")
 (make-aircraft CONTROL-POSITION 2345 123 123 7 -12 -4 40))
(check-expect
 (handle-key CONTROL-AIRCRAFT " ")
 (make-aircraft CONTROL-POSITION 2345 123 123 0 0 -4 45))
(check-expect (handle-key CONTROL-AIRCRAFT "x") CONTROL-AIRCRAFT)

;; Pitch and roll continue across a full turn. Throttle respects its limits.
(check-expect
 (handle-key (set-pitch CONTROL-AIRCRAFT 360) "up")
 (make-aircraft CONTROL-POSITION 2345 123 123 361 -12 -4 45))
(check-expect
 (handle-key (set-pitch CONTROL-AIRCRAFT -360) "down")
 (make-aircraft CONTROL-POSITION 2345 123 123 -361 -12 -4 45))
(check-expect
 (handle-key (set-roll CONTROL-AIRCRAFT -360) "left")
 (make-aircraft CONTROL-POSITION 2345 123 123 7 -362 -4 45))
(check-expect
 (handle-key (set-roll CONTROL-AIRCRAFT 360) "right")
 (make-aircraft CONTROL-POSITION 2345 123 123 7 362 -4 45))
(check-expect
 (handle-key (set-throttle CONTROL-AIRCRAFT 100) "w")
 (make-aircraft CONTROL-POSITION 2345 123 123 7 -12 -4 100))
(check-expect
 (handle-key (set-throttle CONTROL-AIRCRAFT 0) "s")
 (make-aircraft CONTROL-POSITION 2345 123 123 7 -12 -4 0))

;; COCKPIT INSTRUMENTS (cockpit-instruments.rkt)

;; Yoke

(check-expect (render-yoke 0) wheel)
(check-expect (render-yoke 30) (rotate -30 wheel))
(check-expect (render-yoke -30) (rotate 30 wheel))
(check-expect (render-yoke 135) (rotate -135 wheel))
(check-expect (render-yoke 390) (render-yoke 30))

;; Readouts and instrument images

;; Expected images use concrete positions, angles and text rather than calling
;; the function under test to construct its own expected result.

(check-expect (display-number 12.4) "12")
(check-expect (display-number 12.6) "13")
(check-expect (display-number -12.6) "-13")
(check-expect (limit-to 0 100 -5) 0)
(check-expect (limit-to 0 100 50) 50)
(check-expect (limit-to 0 100 105) 100)
(check-expect (heading-text 0) "000°")
(check-expect (heading-text 45) "045°")
(check-expect (heading-text 270) "270°")
(check-expect (heading-text 359.6) "000°")
(check-expect (heading-text -90) "270°")

(define EXPECTED-IDLE-THROTTLE
  (place-images
   (list throttle-handle (text "0%" 12 throttle-detail-color))
   (list (make-posn 80 185) (make-posn 60 205))
   throttle-base))
(check-expect (render-throttle 0) EXPECTED-IDLE-THROTTLE)

(define EXPECTED-EAST-COMPASS
  (place-images
   (list compass-hub (rotate -90 compass-needle)
         (text "090°" 12 compass-detail-color))
   (list (make-posn 71 71) (make-posn 71 71) (make-posn 71 133))
   compass-base))
(check-expect (render-compass 90) EXPECTED-EAST-COMPASS)

;; At 10,000 feet the needle returns to zero; the readout retains the altitude.
(define EXPECTED-TEN-THOUSAND-FEET
  (place-images
   (list altimeter-hub altimeter-needle
         (text "10000 FT" 10 altimeter-detail-color))
   (list (make-posn 71 71) (make-posn 71 71) (make-posn 71 133))
   altimeter-base))
(check-expect (render-altimeter 10000) EXPECTED-TEN-THOUSAND-FEET)

;; An overspeed needle stops at 400 knots, while its readout shows 500 knots.
(define EXPECTED-OVERSPEED
  (place-images
   (list airspeed-hub (rotate -135 airspeed-needle)
         (text "500 KT" 10 airspeed-detail-color))
   (list (make-posn 71 71) (make-posn 71 71) (make-posn 71 133))
   airspeed-base))
(check-expect (render-airspeed 500) EXPECTED-OVERSPEED)

;; A descent beyond the scale stops the needle at -2,000 feet/minute.
(define EXPECTED-FAST-DESCENT
  (place-images
   (list vertical-speed-hub (rotate 240 vertical-speed-needle)
         (text "-3000 FT/MIN" 8 vertical-speed-detail-color))
   (list (make-posn 71 71) (make-posn 71 71) (make-posn 71 133))
   vertical-speed-base))
(check-expect (render-vspeed -3000) EXPECTED-FAST-DESCENT)

;; Nose-up 10 degrees moves the landscape down 16 pixels in level bank.
(define EXPECTED-NOSE-UP-HORIZON
  (place-images
   (list (text "PITCH 10°     ROLL 0°" 10 horizon-detail-color)
         horizon-aircraft horizon-window-outline
         (place-image horizon-landscape 74 74 horizon-window))
   (list (make-posn 85 158) (make-posn 85 85)
         (make-posn 85 85) (make-posn 85 85))
   horizon-base))
(check-expect (render-horizon 10 0) EXPECTED-NOSE-UP-HORIZON)

;; An inverted aircraft sees ground above the horizon and sky below it.
(check-expect (crop 25 40 1 1 (render-horizon 0 180))
              (rectangle 1 1 "solid" horizon-ground-color))
(check-expect (crop 25 130 1 1 (render-horizon 0 180))
              (rectangle 1 1 "solid" horizon-sky-color))
(check-expect (render-horizon 10 -450) (render-horizon 10 -90))
(check-expect (crop 25 40 1 1 (render-horizon 90 30))
              (rectangle 1 1 "solid" horizon-sky-color))
(check-expect (crop 25 40 1 1 (render-horizon 180 0))
              (rectangle 1 1 "solid" horizon-ground-color))
(check-expect (crop 25 130 1 1 (render-horizon -180 0))
              (rectangle 1 1 "solid" horizon-sky-color))
(check-expect (crop 25 130 1 1 (render-horizon 270 30))
              (rectangle 1 1 "solid" horizon-ground-color))
(check-expect (crop 11 27 148 116 (render-horizon 90 0))
              (crop 11 27 148 116 (render-horizon 91 0)))
(check-expect (crop 11 27 148 116 (render-horizon 270 0))
              (crop 11 27 148 116 (render-horizon 269 0)))
(check-expect (crop 11 27 148 116 (render-horizon 150 35))
              (crop 11 27 148 116 (render-horizon 30 215)))
(check-expect (render-horizon 360 20) (render-horizon 0 20))
(check-expect (render-horizon -370 20) (render-horizon -10 20))

;; Full-panel example verifies instrument placement and display scaling.
(define EXPECTED-PREVIEW-LAYOUT
  (place-images
   (list WHEEL THROTTLE COMPASS ALTIMETER AIRSPEED VERTICAL-SPEED HORIZON
         map-area cockpit)
   (list (make-posn 480 490) (make-posn 290 440) (make-posn 650 450)
         (make-posn 320 290) (make-posn 650 290) (make-posn 205 290)
         (make-posn 480 290) (make-posn 835 415) (make-posn 480 270))
      day-canvas))
(check-expect
 (compose-cockpit WHEEL throttle compass altimeter airspeed vertical-speed horizon map-area)
 EXPECTED-PREVIEW-LAYOUT)

;; COCKPIT RENDERING (render.rkt)

;; Instrument unit conversions

(check-within (metres-to-feet 0) 0 0.000001)
(check-within (metres-to-feet 0.3048) 1 0.000001)
(check-within (metres-to-feet -0.3048) -1 0.000001)
(check-within (mps-to-knots 0) 0 0.000001)
(check-within (mps-to-knots (/ 1852 3600)) 1 0.000001)
(check-within (mps-to-feet-per-minute 0) 0 0.000001)
(check-within (mps-to-feet-per-minute 0.3048) 60 0.000001)
(check-within (mps-to-feet-per-minute -0.3048) -60 0.000001)

;; Expected cockpit for a concrete aircraft with independently specified units.
(define AIRCRAFT-DISPLAY-EXAMPLE
  (make-aircraft POSITION-EAST 3048 (/ 463 9) 90 5 15 (/ 127 25) 75))
(define EXPECTED-COCKPIT-EXAMPLE
  (compose-cockpit (render-yoke 15) (render-throttle 75) (render-compass 90)
                   (render-altimeter 10000) (render-airspeed 100)
                   (render-vspeed 1000) (render-horizon 5 15) map-area))
(check-expect (render-cockpit AIRCRAFT-DISPLAY-EXAMPLE map-area)
              EXPECTED-COCKPIT-EXAMPLE)
(check-expect (image-width (render-cockpit AIRCRAFT-LEVEL map-area)) 960)
(check-expect (image-height (render-cockpit AIRCRAFT-CLIMBING map-area)) 540)
(check-expect (image-width (render-cockpit-to-fit AIRCRAFT-LEVEL 1920 1080 map-area)) 1920)
(check-expect (image-height (render-cockpit-to-fit AIRCRAFT-LEVEL 1440 900 map-area)) 900)

;; CLOUD ANIMATION (cloud_animations.rkt)
;; Matching examples were moved to the marked MovingCloud/CloudWorld section below.

(define example-left-cloud (make-moving-cloud "cloud" -1 0))
(define example-right-cloud (make-moving-cloud "defined" 1 150))
(check-expect (moving-cloud-age (advance-cloud example-left-cloud)) 1)
(check-expect (cloud-animation-tick (make-cloud-world empty 10))
              (make-cloud-world empty 9))

;; WINDSHIELD WATER AND WIPER DEMO (windshield_rain.rkt)
;; Four matching examples were moved to the marked rain sections below.

(check-expect (windshield-frame (windshield-tick (make-windshield empty 7 2 #false 0))) 8)
(check-expect (windshield-wipers (windshield-key start-windshield "w")) #true)
(check-expect (windshield-key start-windshield "x") start-windshield)
(check-expect (wiper-angle 90) 0)

(define drop-in-sweep (make-raindrop 250 120 3))
(define drop-outside-sweep (make-raindrop 330 120 3))
(check-expect (wipe-drops (list drop-in-sweep drop-outside-sweep) 27)
              (list drop-outside-sweep))

;; CRASH ANIMATION (crash.rkt)

(define CRASH-EXAMPLE (make-crash AIRCRAFT-LEVEL (rectangle 320 180 "solid" "gray") 1000 0))
(define GAME-OVER-EXAMPLE
  (make-crash (crash-aircraft CRASH-EXAMPLE) (crash-cockpit CRASH-EXAMPLE)
              (crash-started-at CRASH-EXAMPLE) GAME-OVER-TICK))

(check-expect (crash-tick (advance-crash CRASH-EXAMPLE 2400)) 42)
(check-expect (advance-crash CRASH-EXAMPLE 5500) GAME-OVER-EXAMPLE)
(check-expect (advance-crash GAME-OVER-EXAMPLE 7000) GAME-OVER-EXAMPLE)
(check-expect (image-width (draw-crash CRASH-EXAMPLE)) 320)
(check-expect (image-height (draw-crash GAME-OVER-EXAMPLE)) 180)

;; LAUNCHER MENU (launcher-menu.rkt)

(check-expect (map airframe-for-key (list "1" "2" "3" "4" "5" "6" "7" "8" "9"))
              (list B2-SPIRIT BOEING-737 SPITFIRE CESSNA-172 QUICKSILVER-MX PIPER-CUB SR-71 X-2
                    TEST-PLANE))
(check-expect (airframe-for-key "left") #false)
(check-expect (airframe-for-key "0") #false)
(check-expect (image-width (render-menu (resize-menu INITIAL-MENU 1920 1080))) 1920)
(check-expect (image-height (render-menu (resize-menu INITIAL-MENU 1440 900))) 900)

;; Shared route fixtures for remaining menu and touchdown tests

(define ROUTE-TEST-TILE (square 256 "solid" "white"))

(: with-route-test-tile (Menu -> Menu))
;; Installs an already loaded tile so route selection can run offline.
(define (with-route-test-tile menu)
  (make-menu (menu-tick menu) (menu-width menu) (menu-height menu)
             (menu-size menu) (menu-foreground menu) (menu-points menu)
             (delay/strict ROUTE-TEST-TILE) (delay/strict ROUTE-TEST-TILE)))

;; At 1920 × 1080, the maps start at (70, 433) and (1557, 433), with 293-pixel sides.
(define ROUTE-TEST-MENU (with-route-test-tile (resize-menu INITIAL-MENU 1920 1080)))

(define ROUTE-TEST-SELECTED
  (select-menu-point (select-menu-point ROUTE-TEST-MENU 170 533) 1757 583))
(define ROUTE-TEST-POINTS (menu-points ROUTE-TEST-SELECTED))
(define ROUTE-TEST-DEPARTURE (pick-points-takeoff ROUTE-TEST-POINTS))
(define ROUTE-TEST-ARRIVAL (pick-points-landing ROUTE-TEST-POINTS))
(define ROUTE-TEST-PANNED (browse-menu-map ROUTE-TEST-SELECTED "right"))
(define ROUTE-TEST-ZOOMED (browse-menu-map ROUTE-TEST-PANNED "+"))
;; ORIGINAL MAPPING TESTS (Edoardo Fiorini; moved from mapping.rkt)
;; Original active test cases and inputs are retained. Numerical reference
;; values and absolute tolerances are corrected where necessary.
;; The default suite uses synthetic images for the six tile-size and marker
;; checks. Set PF1_LIVE_MAP_TESTS=1 to use real OpenStreetMap downloads.
(define RUN-LIVE-MAP-TESTS? (equal? (getenv "PF1_LIVE_MAP_TESTS") "1"))
(if RUN-LIVE-MAP-TESTS?
    (displayln "Mapping tests: live OpenStreetMap fetches enabled.")
    (displayln "Mapping tests: offline fixtures; no live tile downloads (PF1_LIVE_MAP_TESTS=1 to enable)."))
    
; ===== Shared test coordinates (used by both mapping.rkt and map_point_picker.rkt tests) =====

(define LUGANO_coord (make-degree-coordinate 8.9600 46.0101))
(define ZURICH_coord (make-degree-coordinate 8.5417 47.3769))
(define ROME_coord (make-degree-coordinate 12.4964 41.9028))
(define NEWYORK_coord (make-degree-coordinate -74.0060 40.7128))
(define MOSCOW_coord (make-degree-coordinate 37.6173 55.7558))
(define MANILA_coord (make-degree-coordinate 120.9842 14.5995))

; ===== mapping.rkt tests =====

(define DISTANCE_1 (make-Position 394 -9029 0))
(define DISTANCE_2 (make-Position 15 196 359))
(define DISTANCE_3 (make-Position -803 30 22))
(define DISTANCE_4 (make-Position 0 0 0))
(define DISTANCE_5 (make-Position 399339 -193847 68))
(define DISTANCE_6 (make-Position 0 -1 11))

; Check absolute coordinate error within 0.000001 degrees.
(check-within (distance->degree-coord DISTANCE_1 LUGANO_coord) (make-degree-coordinate 8.965096019 45.928991484) 0.000001)
(check-within (distance->degree-coord DISTANCE_2 ZURICH_coord) (make-degree-coordinate 8.541898984 47.378660690) 0.000001)
(check-within (distance->degree-coord DISTANCE_3 ROME_coord) (make-degree-coordinate 12.486708151 41.903069493) 0.000001)
(check-within (distance->degree-coord DISTANCE_4 NEWYORK_coord) (make-degree-coordinate -74.006000000 40.712800000) 0.000001)
(check-within (distance->degree-coord DISTANCE_5 MOSCOW_coord) (make-degree-coordinate 43.992226953 54.014450737) 0.000001)
(check-within (distance->degree-coord DISTANCE_6 MANILA_coord) (make-degree-coordinate 120.984200000 14.599491017) 0.000001)

(define ZOOM_1 7)
(define ZOOM_2 19)
(define ZOOM_3 2)
(define ZOOM_4 12)
(define ZOOM_5 8)
(define ZOOM_6 16)

(check-expect (coordinates->tile-columns LUGANO_coord ZOOM_1) (make-posn 67 45))
(check-expect (coordinates->tile-columns ZURICH_coord ZOOM_2) (make-posn 274583 183598))
(check-expect (coordinates->tile-columns ROME_coord ZOOM_3) (make-posn 2 1))
(check-expect (coordinates->tile-columns NEWYORK_coord ZOOM_4) (make-posn 1205 1540))
(check-expect (coordinates->tile-columns MOSCOW_coord ZOOM_5) (make-posn 154 80))
(check-expect (coordinates->tile-columns MANILA_coord ZOOM_6) (make-posn 54792 30081))

(check-within (coordinates->tile-columns-raw LUGANO_coord ZOOM_1) (make-posn 67.185777778 45.532337291) 0.000001)
(check-within (coordinates->tile-columns-raw ZURICH_coord ZOOM_2) (make-posn 274583.752248889 183598.138922324) 0.000001)
(check-within (coordinates->tile-columns-raw ROME_coord ZOOM_3) (make-posn 2.138848889 1.486320318) 0.000001)
(check-within (coordinates->tile-columns-raw NEWYORK_coord ZOOM_4) (make-posn 1205.976177778 1540.017349665) 0.000001)
(check-within (coordinates->tile-columns-raw MOSCOW_coord ZOOM_5) (make-posn 154.750080000 80.026257867) 0.000001)
(check-within (coordinates->tile-columns-raw MANILA_coord ZOOM_6) (make-posn 54792.501475556 30081.005911198) 0.000001)

(define TILE_COLS_LUGANO (make-posn 67 45))
(define TILE_COLS_ZURICH (make-posn 274583 183598))
(define TILE_COLS_ROME (make-posn 2 1))
(define TILE_COLS_NEWYORK (make-posn 1205 1540))
(define TILE_COLS_MOSCOW (make-posn 154 80))
(define TILE_COLS_MANILA (make-posn 54792 30081))

(check-expect (get-url TILE_COLS_LUGANO 7)
              "https://tile.openstreetmap.org/7/67/45.png")

(check-expect (get-url TILE_COLS_ZURICH 19)
              "https://tile.openstreetmap.org/19/274583/183598.png")

(check-expect (get-url TILE_COLS_ROME 2)
              "https://tile.openstreetmap.org/2/2/1.png")

(check-expect (get-url TILE_COLS_NEWYORK 12)
              "https://tile.openstreetmap.org/12/1205/1540.png")

(check-expect (get-url TILE_COLS_MOSCOW 8)
              "https://tile.openstreetmap.org/8/154/80.png")
(check-expect (get-url TILE_COLS_MANILA 16)
              "https://tile.openstreetmap.org/16/54792/30081.png")

(define DISTANCE_7 (make-Position 0 0 0))
(define DISTANCE_8 (make-Position 2949 -220 19))
(define DISTANCE_9 (make-Position 96 12 344))
(define DISTANCE_10 (make-Position -102039 49494 0))
(define DISTANCE_11 (make-Position 69287 -3910 229))
(define DISTANCE_12 (make-Position -39 293 3))

(define URL_1 "https://tile.openstreetmap.org/7/67/45.png")
(define URL_2 "https://tile.openstreetmap.org/19/274640/183602.png")
(define URL_3 "https://tile.openstreetmap.org/2/2/1.png")
(define URL_4 "https://tile.openstreetmap.org/12/1192/1533.png")
(define URL_5 "https://tile.openstreetmap.org/8/155/80.png")
(define URL_6 "https://tile.openstreetmap.org/16/54792/30080.png")

(check-expect (position->tile-url DISTANCE_7 LUGANO_coord 7) URL_1)

(check-expect (position->tile-url DISTANCE_8 ZURICH_coord 19) URL_2)

(check-expect (position->tile-url DISTANCE_9 ROME_coord 2) URL_3)

(check-expect (position->tile-url DISTANCE_10 NEWYORK_coord 12) URL_4)

(check-expect (position->tile-url DISTANCE_11 MOSCOW_coord 8) URL_5)

(check-expect (position->tile-url DISTANCE_12 MANILA_coord 16) URL_6)

;; Test the renderer with local 256x256 images by default. In live mode,
;; each URL is fetched once and the same image is reused by the marker tests.
(: mapping-test-tile (String String -> Image))
(define (mapping-test-tile url color)
  (if RUN-LIVE-MAP-TESTS?
      (load-tile-from-url url)
      (square 256 "solid" color)))

(define TILE_1 (mapping-test-tile URL_1 "white"))
(define TILE_2 (mapping-test-tile URL_2 "lightgray"))
(define TILE_3 (mapping-test-tile URL_3 "lightblue"))
(define TILE_4 (mapping-test-tile URL_4 "lightgreen"))
(define TILE_5 (mapping-test-tile URL_5 "wheat"))
(define TILE_6 (mapping-test-tile URL_6 "pink"))

; Checking whether the image has the expected
; dimensions (256x256px)
(check-expect (make-posn (image-width TILE_1) (image-height TILE_1))
              (make-posn 256 256))
(check-expect (make-posn (image-width TILE_2) (image-height TILE_2))
              (make-posn 256 256))
(check-expect (make-posn (image-width TILE_3) (image-height TILE_3))
              (make-posn 256 256))
(check-expect (make-posn (image-width TILE_4) (image-height TILE_4))
              (make-posn 256 256))
(check-expect (make-posn (image-width TILE_5) (image-height TILE_5))
              (make-posn 256 256))
(check-expect (make-posn (image-width TILE_6) (image-height TILE_6))
              (make-posn 256 256))

;; Original direct image comparisons are intentionally disabled: two requests
;; for the same live map tile can return different pixels as the map changes.
;; Do not enable these in the offline suite. URL and marker checks above/below
;; remain deterministic; live mode checks the downloaded image dimensions.
;(check-expect (deg_coordinates->tile DISTANCE_7 LUGANO_coord 7) TILE_1)
;(check-expect (deg_coordinates->tile DISTANCE_8 ZURICH_coord 19) TILE_2)
;(check-expect (deg_coordinates->tile DISTANCE_9 ROME_coord 2) TILE_3)
;(check-expect (deg_coordinates->tile DISTANCE_10 NEWYORK_coord 12) TILE_4)
;(check-expect (deg_coordinates->tile DISTANCE_11 MOSCOW_coord 8) TILE_5)
;(check-expect (deg_coordinates->tile DISTANCE_12 MANILA_coord 16) TILE_6)

(check-within (get-tile-pixel-remainder LUGANO_coord 7)
              (make-posn 47.559111 136.278346) 0.001)

(check-within (get-tile-pixel-remainder ZURICH_coord 19)
              (make-posn 192.575716 35.564115) 0.001)

(check-within (get-tile-pixel-remainder ROME_coord 2)
              (make-posn 35.545316 124.498001) 0.001)

(check-within (get-tile-pixel-remainder NEWYORK_coord 12)
              (make-posn 249.901511 4.441514) 0.001)

(check-within (get-tile-pixel-remainder MOSCOW_coord 8)
              (make-posn 192.020480 6.722014) 0.001)

(check-within (get-tile-pixel-remainder MANILA_coord 16)
              (make-posn 128.377742 1.513267) 0.001)

(define HEADING_1 0)
(define HEADING_2 90)
(define HEADING_3 -123.79999)
(define HEADING_4 264)
(define HEADING_5 0.02929289)
(define HEADING_6 36.97)

(define PIXEL_OFFSET_1 (make-posn 47.559111 136.278346))
(define PIXEL_OFFSET_2 (make-posn 192.575716 35.564115))
(define PIXEL_OFFSET_3 (make-posn 35.545316 124.498001))
(define PIXEL_OFFSET_4 (make-posn 249.901511 4.441514))
(define PIXEL_OFFSET_5 (make-posn 192.020480 6.722014))
(define PIXEL_OFFSET_6 (make-posn 128.377742 1.513267))

(define MARKED_IMAGE_1 (place-image (rotate HEADING_1 airplane_marker)
                                   (posn-x PIXEL_OFFSET_1) (posn-y PIXEL_OFFSET_1) TILE_1))

(define MARKED_IMAGE_2 (place-image (rotate HEADING_2 airplane_marker)
                                   (posn-x PIXEL_OFFSET_2) (posn-y PIXEL_OFFSET_2) TILE_2))

(define MARKED_IMAGE_3 (place-image (rotate HEADING_3 airplane_marker)
                                   (posn-x PIXEL_OFFSET_3) (posn-y PIXEL_OFFSET_3) TILE_3))

(define MARKED_IMAGE_4 (place-image (rotate HEADING_4 airplane_marker)
                                   (posn-x PIXEL_OFFSET_4) (posn-y PIXEL_OFFSET_4) TILE_4))

(define MARKED_IMAGE_5 (place-image (rotate HEADING_5 airplane_marker)
                                   (posn-x PIXEL_OFFSET_5) (posn-y PIXEL_OFFSET_5) TILE_5))

(define MARKED_IMAGE_6 (place-image (rotate HEADING_6 airplane_marker)
                                   (posn-x PIXEL_OFFSET_6) (posn-y PIXEL_OFFSET_6) TILE_6))

(check-expect (add_marker_to_map LUGANO_coord HEADING_1 7 TILE_1) MARKED_IMAGE_1)
(check-expect (add_marker_to_map ZURICH_coord HEADING_2 19 TILE_2) MARKED_IMAGE_2)
(check-expect (add_marker_to_map ROME_coord HEADING_3 2 TILE_3) MARKED_IMAGE_3)
(check-expect (add_marker_to_map NEWYORK_coord HEADING_4 12 TILE_4) MARKED_IMAGE_4)
(check-expect (add_marker_to_map MOSCOW_coord HEADING_5 8 TILE_5) MARKED_IMAGE_5)
(check-expect (add_marker_to_map MANILA_coord HEADING_6 16 TILE_6) MARKED_IMAGE_6)

(check-expect (altitude->zoom 1933) 13)
(check-expect (altitude->zoom 20004) 9)
(check-expect (altitude->zoom 343) 15)
(check-expect (altitude->zoom 0) 19)
(check-expect (altitude->zoom 111900) 7)
(check-expect (altitude->zoom -900) 19)

(check-within (distance-to-point (make-degree-coordinate 59.3915 12.2020)
                                  (make-degree-coordinate 0.29284 -86.1819))
              11142592 2000)

(check-within (distance-to-point (make-degree-coordinate 0.29284 -86.1819)
                                  (make-degree-coordinate -63.12 50.9))
              15464044 2000)

(check-within (distance-to-point (make-degree-coordinate 59.3915 12.2020)
                                  (make-degree-coordinate -63.12 50.9))
              11078264 2000)

(check-expect (has_aircraft_arrived? (make-degree-coordinate 28.2929 -19.393)
                                      (make-degree-coordinate 28.3400 -19.394) 10000) #true)

(check-expect (has_aircraft_arrived? (make-degree-coordinate 78.493 12.404)
                                      (make-degree-coordinate 78.497 12.454) 100) #false)

(check-expect (has_aircraft_arrived? (make-degree-coordinate 44.13 89.99)
                                      (make-degree-coordinate 44.13 0) 40000) #false)

; ===== map_point_picker.rkt tests =====

(define TILE-1 (make-posn 1 3))
(define TILE-2 (make-posn 492 399))
(define TILE-3 (make-posn -189 20))

(define ZOOM-1 2)
(define ZOOM-2 15)
(define ZOOM-3 8)

(check-within (tile_and_remainder->deg_coord TILE-1 ZOOM-1 0 0) (make-degree-coordinate -90 -66.5132) 0.1)
(check-within (tile_and_remainder->deg_coord TILE-2 ZOOM-2 73 -12) (make-degree-coordinate -173.7927 84.6705) 0.1)
(check-within (tile_and_remainder->deg_coord TILE-3 ZOOM-3 4 5) (make-degree-coordinate -440.1563 80.8728) 0.1)

(check-within (handle-mouse (make-pick-points LUGANO_coord ZURICH_coord
                                              LUGANO_coord ZURICH_coord
                                              #true (make-posn 8 8)) #true 0 0)
              (make-pick-points (make-degree-coordinate 8.4375 46.07323062540836) ZURICH_coord
                                              (make-degree-coordinate 8.4375 46.07323062540836) ZURICH_coord
                                              #true (make-posn 8 8)) 0.05)

(check-within (handle-mouse (make-pick-points ROME_coord NEWYORK_coord
                                              ROME_coord (make-degree-coordinate -74.0144 40.743)
                                              #false (make-posn 13 13)) #true 0.76 0.12)
              (make-pick-points (make-degree-coordinate 12.513867188 41.931053450) NEWYORK_coord
                                              (make-degree-coordinate 12.513867188 41.931053450)
                                              (make-degree-coordinate -74.0144 40.743)
                                              #false (make-posn 13 13)) 0.05)

(check-within (handle-mouse (make-pick-points MANILA_coord MOSCOW_coord
                                              MANILA_coord MOSCOW_coord
                                              #true (make-posn 2 19)) #true 0.46 0.99)
              (make-pick-points (make-degree-coordinate 131.4 0.900) MOSCOW_coord
                                              (make-degree-coordinate 131.4 0.900) MOSCOW_coord
                                              #true (make-posn 2 19)) 0.05)

(define PICK-POINTS-1 (make-pick-points LUGANO_coord ZURICH_coord LUGANO_coord ZURICH_coord #true (make-posn 7 7)))
(define PICK-POINTS-2 (make-pick-points LUGANO_coord ZURICH_coord LUGANO_coord ZURICH_coord #false (make-posn 7 7)))
(define PICK-POINTS-3 (make-pick-points ROME_coord MOSCOW_coord ROME_coord MOSCOW_coord #false (make-posn 13 14)))
(define PICK-POINTS-4 (make-pick-points ROME_coord MOSCOW_coord ROME_coord MOSCOW_coord #true (make-posn 13 14)))

(define PICK-POINTS-CHECK-1 (make-pick-points LUGANO_coord ZURICH_coord (make-degree-coordinate 8.96 44.0222) ZURICH_coord #true (make-posn 7 7)))
(define PICK-POINTS-CHECK-2 (make-pick-points LUGANO_coord ZURICH_coord LUGANO_coord (make-degree-coordinate 14.1667 47.3769) #false (make-posn 7 7)))
(define PICK-POINTS-CHECK-3 (make-pick-points ROME_coord MOSCOW_coord ROME_coord (make-degree-coordinate 37.6612 55.7186) #false (make-posn 13 14)))

(check-within (move-view PICK-POINTS-1 0 1 0) PICK-POINTS-CHECK-1 0.1)
(check-within (move-view PICK-POINTS-2 2 0 0) PICK-POINTS-CHECK-2 0.1)
(check-within (move-view PICK-POINTS-3 2 3 0) PICK-POINTS-CHECK-3 0.1)

(check-within (shift_point LUGANO_coord 0 1 12 0) (make-degree-coordinate 8.9600 45.9490) 0.1)
(check-within (shift_point MOSCOW_coord 1 0 19 0) (make-degree-coordinate 37.617986646 55.7558) 0.1)
(check-within (shift_point ROME_coord 0 1 2 0) (make-degree-coordinate 12.4964 -40.0438) 0.1)
(check-within (shift_point MANILA_coord 0 0 0 0) MANILA_coord 0.1)

(check-expect (change-editing-point PICK-POINTS-1) PICK-POINTS-2)
(check-expect (change-editing-point PICK-POINTS-3) PICK-POINTS-4)

;; FLIGHT UPDATES AND TAKEOFF (main.rkt)

;; Initial aircraft

(: initial-flight-view (Airframe Integer Integer -> FlightView))
;; Starts a test flight with the default map origin for both endpoints.
(define (initial-flight-view plane-type width height)
  (initial-route-flight-view plane-type width height MAP-ORIGIN MAP-ORIGIN))

(check-expect (flight-view-aircraft (initial-flight-view BOEING-737 960 540))
              (make-aircraft INITIAL-POSITION 0 0 0 0 0 0 0))
(check-expect (flight-view-aircraft (initial-flight-view CESSNA-172 960 540))
              INITIAL-CONDITION)

;; Offline cockpit request used by the touchdown tests.
(define ROUTE-TEST-COCKPIT-ZOOM (altitude->zoom 0))
;; Leave the promise unforced so a wrong tile key cannot start a real download.
(define ROUTE-TEST-COCKPIT-TILE
  (make-tile-request (position->tile-url INITIAL-POSITION ROUTE-TEST-DEPARTURE
                                         ROUTE-TEST-COCKPIT-ZOOM)
                     (delay #false) (box ROUTE-TEST-TILE)))
;; Free fall and ground contact

(define FREEFALL-EXAMPLE
  (make-aircraft INITIAL-POSITION 1000 0 0 0 0 0 0))

;; From rest with no thrust or lift, one tick applies gravitational acceleration.
(check-within
 (update-world BOEING-737 FREEFALL-EXAMPLE)
 (make-aircraft INITIAL-POSITION
                (- 1000 (* 9.80665 FLIGHT-DT FLIGHT-DT))
                (* 9.80665 FLIGHT-DT)
                0 0 0 (- (* 9.80665 FLIGHT-DT)) 0)
 0.000001)
(check-expect (ground-reached? FREEFALL-EXAMPLE) #false)
(check-expect (ground-reached? INITIAL-CONDITION) #true)
(check-expect
 (ground-reached? (make-aircraft INITIAL-POSITION -1 0 0 0 0 0 0))
 #true)

;; Ground controls and takeoff

(define PARKED-VIEW (initial-flight-view CESSNA-172 960 540))
(define ROTATION-VIEW
  (make-flight-view (make-aircraft INITIAL-POSITION 0 42 0 8 0 0 100)
                    CESSNA-172 960 540 #true #false map-area MAP-ORIGIN MAP-ORIGIN
                    start-cloud-world dry-windshield))
(check-expect (flight-ended? (advance-flight PARKED-VIEW)) #false)
(check-expect (flight-view-aircraft (control-flight PARKED-VIEW "right")) INITIAL-CONDITION)
(check-expect (aircraft-pitch (flight-view-aircraft (control-flight PARKED-VIEW "down"))) -1)
(check-expect
 (aircraft-pitch
  (flight-view-aircraft
   (foldl (lambda (key flight) (control-flight flight key))
          PARKED-VIEW
          (make-list 13 "up"))))
 13)
(check-expect (flight-view-grounded? (advance-flight ROTATION-VIEW)) #false)
(check-expect (flight-ended? (make-flight-view INITIAL-CONDITION CESSNA-172 960 540 #false #false map-area
                                             MAP-ORIGIN MAP-ORIGIN
                                             start-cloud-world dry-windshield))
              #true)

;; Touchdown and takeoff again using the flight step without tile downloads

(check-expect
 (map (lambda (vspeed)
        (safe-touchdown? (make-aircraft INITIAL-POSITION 0 70 0 0 0 vspeed 0)))
      (list -5001/1000 -5 0 1/1000))
 (list #false #true #true #false))

;; Attitude limits are inclusive and whole turns do not change attitude.
(check-expect
 (map (lambda (pitch)
        (safe-touchdown? (make-aircraft INITIAL-POSITION 0 70 0 pitch 0 -1 0)))
      (list -11 -10 15 16 350 375 180))
 (list #false #true #true #false #true #true #false))
(check-expect
 (map (lambda (roll)
        (safe-touchdown? (make-aircraft INITIAL-POSITION 0 70 0 0 roll -1 0)))
      (list -16 -15 15 16 345 375 180))
 (list #false #true #true #false #true #true #false))

;; A gentle touchdown levels both pitch and bank as the ground roll starts.
(define APPROACH-PLANE
  (make-aircraft INITIAL-POSITION 1/100 70 0 1 10 -1 0))
(define APPROACH-VIEW
  (make-flight-view APPROACH-PLANE CESSNA-172 960 540 #false
                    ROUTE-TEST-COCKPIT-TILE map-area ROUTE-TEST-DEPARTURE ROUTE-TEST-ARRIVAL
                    start-cloud-world dry-windshield))
(define LANDED-VIEW (advance-flight APPROACH-VIEW))
(define LANDED-PLANE (flight-view-aircraft LANDED-VIEW))
(define TOUCHDOWN-PLANE (update-world CESSNA-172 APPROACH-PLANE))
(check-expect (flight-view-grounded? LANDED-VIEW) #true)
(check-expect (flight-ended? LANDED-VIEW) #false)
(check-expect (list (aircraft-altitude LANDED-PLANE) (aircraft-vspeed LANDED-PLANE)
                    (aircraft-pitch LANDED-PLANE) (aircraft-roll LANDED-PLANE))
              (list 0 0 0 0))
(check-within (aircraft-airspeed LANDED-PLANE)
              (calculate-horizontal-speed (aircraft-airspeed TOUCHDOWN-PLANE)
                                          (aircraft-vspeed TOUCHDOWN-PLANE))
              0.0001)
(check-expect (flight-view-grounded? (advance-flight LANDED-VIEW)) #true)
(check-expect (flight-view-grounded?
               (advance-flight (control-flight-scene LANDED-VIEW "up"))) #false)
;; Use a descent that still exceeds 5 m/s after the physics step.
(define HARD-APPROACH-PLANE
  (make-aircraft INITIAL-POSITION 1/100 70 0 0 0 -6 0))
(define HARD-TOUCHDOWN-VIEW
  (advance-flight (with-flight-state APPROACH-VIEW HARD-APPROACH-PLANE
                                    #false start-cloud-world dry-windshield)))
(check-expect (< (aircraft-vspeed (flight-view-aircraft HARD-TOUCHDOWN-VIEW)) -5) #true)
(check-expect (flight-view-grounded? HARD-TOUCHDOWN-VIEW) #false)
(check-expect (flight-ended? HARD-TOUCHDOWN-VIEW) #true)

;; An otherwise gentle touchdown with excessive bank must not succeed.
(define BANKED-TOUCHDOWN-VIEW
  (advance-flight (with-flight-state APPROACH-VIEW
                                    (set-roll APPROACH-PLANE 30)
                                    #false start-cloud-world dry-windshield)))
(check-expect (flight-view-grounded? BANKED-TOUCHDOWN-VIEW) #false)
(check-expect (flight-ended? BANKED-TOUCHDOWN-VIEW) #true)

;; Completion must occur only on a safe touchdown at the destination.
;; Use pure scene predicates to avoid playing sounds or downloading tiles in tests.
(define NEAR-APPROACH
  (make-flight-view APPROACH-PLANE CESSNA-172 960 540 #false #false map-area
                    MAP-ORIGIN MAP-ORIGIN start-cloud-world dry-windshield))
(define NEAR-LANDED (advance-flight NEAR-APPROACH))
(define FAR-APPROACH
  (make-flight-view APPROACH-PLANE CESSNA-172 960 540 #false #false map-area
                    MAP-ORIGIN (make-degree-coordinate 0 0) start-cloud-world dry-windshield))
(define FAR-LANDED (advance-flight FAR-APPROACH))
(check-expect (at-destination? NEAR-APPROACH) #true)
(check-expect (at-destination? FAR-LANDED) #false)
(check-expect (completed-landing? NEAR-APPROACH NEAR-LANDED) #true)
(check-expect (completed-landing? NEAR-APPROACH NEAR-APPROACH) #false)
(check-expect (completed-landing? NEAR-LANDED NEAR-LANDED) #false)
(check-expect (completed-landing? FAR-APPROACH FAR-LANDED) #false)
(check-expect (flight-view-grounded? FAR-LANDED) #true)
(check-expect (completed-landing? NEAR-APPROACH HARD-TOUCHDOWN-VIEW) #false)
(check-expect (completed-landing? NEAR-APPROACH BANKED-TOUCHDOWN-VIEW) #false)

;; Windshield_rain functions examples

(define RUN-RAIN-DEMO-TEST? #false)
(check-expect (windshield-tick dry-windshield)
              (make-windshield empty 1 0 #false 0))
(check-expect
 (windshield-tick (make-windshield (list (make-raindrop 100 100 3)
                                         (make-raindrop 700 279 3)) 5 0 #false 0))
 (make-windshield (list (make-raindrop 99 103 3)) 6 0 #false 0))
(check-expect (windshield-tick (make-windshield empty 0 0 #true 10))
              (make-windshield empty 1 0 #true 11))
(check-expect (set-rain-strength dry-windshield 3)
              (make-windshield empty 0 3 #false 0))
(check-expect (set-rain-strength (make-windshield empty 10 2 #true 30) 0)
              (make-windshield empty 10 0 #true 30))
(check-expect (toggle-wipers (make-windshield empty 5 2 #true 30))
              (make-windshield empty 5 2 #false 30))
(check-expect (toggle-wipers (toggle-wipers start-windshield)) start-windshield)
(check-expect (windshield-key dry-windshield "w")
              (make-windshield empty 0 0 #true 0))
(check-expect (windshield-key (make-windshield empty 3 2 #true 20) "W")
              (make-windshield empty 3 2 #false 20))
(check-expect
 (if RUN-RAIN-DEMO-TEST?
     (windshield? (run-windshield start-windshield))
     #true)
 #true)
(check-expect (toggle-wipers (make-windshield empty 0 0 #false 0)) (make-windshield empty 0 0 #true 0))
(check-expect (windshield-key (make-windshield empty 0 0 #false 0) "x") (make-windshield empty 0 0 #false 0))
(check-expect (windshield-wiper-phase (windshield-tick (make-windshield empty 0 0 #true 89))) 0)
(check-expect (windshield-beads (windshield-tick dry-windshield)) empty)
(check-expect (length (windshield-beads (windshield-tick (set-rain-strength dry-windshield 2)))) 1)
(check-expect (windshield-strength (set-rain-strength dry-windshield 2)) 2)

;; Windshield controls and cockpit integration

(define DRY-VIEW
  (with-flight-state PARKED-VIEW INITIAL-CONDITION #true start-cloud-world dry-windshield))
(define RAINY-VIEW
  (with-flight-state PARKED-VIEW INITIAL-CONDITION #true start-cloud-world
                     (set-rain-strength dry-windshield 2)))
(define WIPING-VIEW (advance-flight (control-flight RAINY-VIEW "V")))
(define PARKING-VIEW (control-flight WIPING-VIEW "v"))
(check-random (windshield-strength (flight-view-glass (initial-flight-view CESSNA-172 960 540)))
              (* 2 (random 2)))
(check-expect (windshield-strength (flight-view-glass (advance-flight PARKED-VIEW)))
              (windshield-strength (flight-view-glass PARKED-VIEW)))
(check-expect (windshield-strength (flight-view-glass (control-flight RAINY-VIEW "R"))) 2)
(check-expect (aircraft-throttle (flight-view-aircraft WIPING-VIEW)) 0)
(check-expect (aircraft-throttle (flight-view-aircraft (control-flight WIPING-VIEW "w"))) 5)
(check-expect (windshield-wipers (flight-view-glass (control-flight WIPING-VIEW "w"))) #true)
(check-expect (windshield-wipers (flight-view-glass PARKING-VIEW)) #false)
(check-expect (windshield-wiper-phase (flight-view-glass (advance-flight PARKING-VIEW))) 2)
(check-expect (windshield-wiper-phase (flight-view-glass (resize-flight WIPING-VIEW 1440 900))) 1)
(check-expect
 (windshield-wiper-phase
  (foldl (lambda (tick glass) (windshield-tick glass))
         (flight-view-glass PARKING-VIEW)
         (make-list 89 #false)))
 0)
(check-expect (flight-view-clouds (advance-flight PARKED-VIEW)) start-cloud-world)
(check-expect (equal? (flight-view-clouds (advance-flight ROTATION-VIEW)) start-cloud-world) #false)
(check-expect (draw-flight DRY-VIEW) (render-cockpit INITIAL-CONDITION map-area))
(check-expect (equal? (draw-flight RAINY-VIEW) (draw-flight DRY-VIEW)) #false)
(check-expect (image-height (draw-flight (resize-flight WIPING-VIEW 1440 900))) 900)


;; PF1 DESIGN RECIPE: DETERMINISTIC EXAMPLES AND BOUNDARY TESTS
;; Representative data values and additional direct tests, without network,
;; audio playback, or a new big-bang event loop.

;; A MovingCloud and CloudWorld (the existing example-left-cloud and
;; start-cloud-world are also examples of these two data types).
(define example-last-cloud (make-moving-cloud "cloud" -1 end-age))
(define example-finished-cloud (make-moving-cloud "cloud" -1 (add1 end-age)))
(define example-empty-cloud-world (make-cloud-world empty 10))
(define example-one-cloud-world (make-cloud-world (list example-left-cloud) 0))
(define example-pair-cloud-world
  (make-cloud-world
   (list (make-moving-cloud "defined" -1 0)
         (make-moving-cloud "defined" 1 0)) 0))

;; The standalone demo is opt-in because it opens a GUI window.
(define RUN-CLOUD-DEMO-TEST? #false)
(check-expect (choose-cloud-kind 0) "cloud")
(check-expect (choose-cloud-kind 1) "defined")
(check-expect (choose-cloud-side 1) 1)
(check-expect (choose-cloud-side 0) -1)
(check-expect (random-cloud-wait 5 5) 5)
(check-random (random-cloud-wait 45 150) (+ 45 (random 106)))
(check-expect (make-cloud-group "cloud" 1 -1)
              (list (make-moving-cloud "cloud" -1 0)))
(check-expect (make-cloud-group "defined" 2 1)
              (list (make-moving-cloud "defined" -1 0)
                    (make-moving-cloud "defined" 1 0)))
(check-random (random-cloud-group 1)
              (list (make-moving-cloud (choose-cloud-kind (random 2))
                                       (choose-cloud-side (random 2)) 0)))
(check-random (random-cloud-group 2)
              (make-cloud-group (choose-cloud-kind (random 2)) 2
                                (choose-cloud-side (random 2))))
(check-expect (moving-cloud-image example-left-cloud) cloud)
(check-expect (moving-cloud-image example-right-cloud) cloud-defined)
(check-expect (cloud-progress 0) 0)
(check-expect (cloud-progress 200) 1)
(check-expect (cloud-scale-at 0) 1/100)
(check-expect (cloud-scale-at 200) 1)
(check-expect (cloud-exit-progress 100) 0)
(check-expect (cloud-exit-progress 220) 1)
(check-expect (moving-cloud-x example-left-cloud) 480)
(check-expect (moving-cloud-x (make-moving-cloud "cloud" -1 150)) 0)
(check-expect (advance-cloud example-left-cloud)
              (make-moving-cloud "cloud" -1 1))
(check-expect (advance-cloud example-right-cloud)
              (make-moving-cloud "defined" 1 151))
(check-expect (cloud-active? example-last-cloud) #true)
(check-expect (cloud-active? example-finished-cloud) #false)
(check-expect (cloud-animation-tick example-empty-cloud-world)
              (make-cloud-world empty 9))
(check-expect (cloud-animation-tick example-one-cloud-world)
              (make-cloud-world (list (make-moving-cloud "cloud" -1 1)) 0))
(check-expect (draw-one-cloud example-left-cloud canvas)
              (place-image (scale 1/100 cloud) 480 180 canvas))
(check-expect (draw-cloud-layer (make-cloud-world empty 0)) canvas)
(check-expect (image-width (draw-cloud-layer example-pair-cloud-world)) 960)
(check-expect (image-height (draw-cloud-layer example-pair-cloud-world)) 540)
(check-expect (draw-cloud-demo (make-cloud-world empty 0))
              (overlay canvas day-canvas))
(check-expect (image-height (draw-cloud-demo example-one-cloud-world)) 540)
(check-expect
 (if RUN-CLOUD-DEMO-TEST?
     (cloud-world? (run-cloud-animation start-cloud-world))
     #true)
 #true)

;; Preserve boundary, interpolation, lifecycle and rendering cases from
;; the original module and the previous centralized suite.
(check-expect (cloud-scale-at 150) 1)
(check-expect (moving-cloud-x example-right-cloud) 960)
(check-expect (random-cloud-wait 45 45) 45)
(check-expect (length (random-cloud-group 1)) 1)
(check-expect (length (random-cloud-group 2)) 2)
(check-expect (cloud-progress 75) 1/4)
(check-expect (cloud-progress 150) 1)
(check-expect (cloud-exit-progress 150) 0)
(check-expect (cloud-exit-progress 185) 1/2)
(check-expect (cloud-active? (make-moving-cloud "cloud" -1 220)) #true)
(check-expect (cloud-active? (make-moving-cloud "cloud" -1 221)) #false)
(check-expect (draw-cloud-layer start-cloud-world) canvas)
(check-expect (image-width (draw-cloud-demo start-cloud-world)) canvas-width)
(check-expect (image-height (draw-cloud-demo start-cloud-world)) canvas-height)
(check-expect (image-width (draw-one-cloud example-left-cloud canvas))
              canvas-width)
(check-expect (cloud-scale-at 75) 103/400)
(check-expect (cloud-exit-progress 250) 1)
(check-expect (moving-cloud-x (make-moving-cloud "cloud" -1 220)) -402)
(check-expect (moving-cloud-x (make-moving-cloud "defined" 1 220)) 1362)
(check-expect (cloud-active? example-left-cloud) #true)
(check-random (cloud-animation-tick (make-cloud-world (list example-last-cloud) 0))
              (make-cloud-world empty (random-cloud-wait min-wait max-wait)))
(check-random (cloud-animation-tick start-cloud-world)
              (make-cloud-world (random-cloud-group (+ 1 (random 2))) 0))

;; A Completion at time 1000 ms, before any animation frames have elapsed.
;; Its constructor, unlike start-completion, does not play audio.
(define RECIPE-COCKPIT (rectangle 320 180 "solid" "gray"))
(define RECIPE-COMPLETION (make-completion AIRCRAFT-LEVEL RECIPE-COCKPIT 1000 0))
(define RECIPE-COMPLETION-LATER (advance-completion RECIPE-COMPLETION 2000))
(define RECIPE-COMPLETION-FINAL (advance-completion RECIPE-COMPLETION 14000))
(check-expect (completion-done? RECIPE-COMPLETION) #false)
(check-expect (advance-completion RECIPE-COMPLETION 1000) RECIPE-COMPLETION)
(check-expect (completion-tick RECIPE-COMPLETION-LATER) 30)
(check-expect (advance-completion RECIPE-COMPLETION-LATER 1500) RECIPE-COMPLETION-LATER)
(check-expect (completion-aircraft RECIPE-COMPLETION-LATER) AIRCRAFT-LEVEL)
(check-expect (completion-cockpit RECIPE-COMPLETION-LATER) RECIPE-COCKPIT)
(check-expect (completion-tick RECIPE-COMPLETION-FINAL) COMPLETION-END)
(check-expect (completion-done? RECIPE-COMPLETION-FINAL) #true)
(check-expect (image-width (draw-completion RECIPE-COMPLETION-LATER)) 320)
(check-expect (image-height (draw-completion RECIPE-COMPLETION-LATER)) 180)
(check-expect (fade (make-color 12 34 56) 0) (make-color 12 34 56 0))
(check-expect (fade (make-color 12 34 56) 1) (make-color 12 34 56 255))
;; A Firework before, during, and after its animation.
(define RECIPE-FIREWORK (make-firework 18 1/2 1/4 100 (make-color 255 180 70) 0))
(check-expect (draw-firework RECIPE-FIREWORK 0 1/3 RECIPE-COCKPIT) RECIPE-COCKPIT)
(check-expect (draw-firework RECIPE-FIREWORK 100 1/3 RECIPE-COCKPIT) RECIPE-COCKPIT)
(check-expect (image-width (draw-firework RECIPE-FIREWORK 18 1/3 RECIPE-COCKPIT)) 320)
(check-expect (image-height (draw-firework RECIPE-FIREWORK 17 1/3 RECIPE-COCKPIT)) 180)

;; Named representative values of the remaining internal graphical structures.
;; Menu, MenuMapRequest, PickPoints, TileRequest, FlightView, Crash, GlassBead,
;; Windshield, Aircraft, Airframe, Position and DegreeCoordinate already have
;; examples in earlier sections of this suite or their implementation modules.
(define RECIPE-MENU-OPTION (make-menu-option CESSNA-172 (square 10 "solid" "gray")))
(define RECIPE-ROUTE-SQUARE (make-route-square 10 20 30))
(define RECIPE-FLYBY (make-flyby (square 10 "solid" "gray") 100 0 1/2 0 #false))
(define RECIPE-BURST (make-burst 40 1/2 1/2 100))
(check-expect (route-square-contains? RECIPE-ROUTE-SQUARE 25 35) #true)
(check-expect (route-square-contains? RECIPE-ROUTE-SQUARE 9 35) #false)
(check-expect (image-width (render-option RECIPE-MENU-OPTION 0)) OPTION-WIDTH)
(check-expect (image-height (render-option RECIPE-MENU-OPTION 0)) OPTION-HEIGHT)
(check-expect (image-width (place-flyby RECIPE-FLYBY 20 1 RECIPE-COCKPIT)) 320)
(check-expect (paint-burst RECIPE-BURST 0 1/3 RECIPE-COCKPIT) RECIPE-COCKPIT)

;; Scalar data examples of constrained types defined by Sludges.
(: RECIPE-DEGREE Degree)
(define RECIPE-DEGREE 90)
(: RECIPE-THROTTLE Throttle)
(define RECIPE-THROTTLE 50)

;; Rain helper boundaries: no random inputs or expensive image comparisons.

(define RAIN-EXAMPLE-CANVAS (rectangle 960 540 "solid" "transparent"))
(check-expect (draw-one-drop (make-raindrop 100 50 3) RAIN-EXAMPLE-CANVAS)
              (place-image drop-image 100 50 RAIN-EXAMPLE-CANVAS))
(check-expect (draw-one-drop (make-raindrop 700 200 5) cloudy-day)
              (place-image drop-image 700 200 cloudy-day))
(check-expect (draw-one-wiper 250 0 RAIN-EXAMPLE-CANVAS)
              (place-image wiper-image 250 280 RAIN-EXAMPLE-CANVAS))
(check-expect (draw-one-wiper 710 90 cloudy-day)
              (place-image (rotate 90 wiper-image) 710 280 cloudy-day))
(check-expect (draw-wipers dry-windshield cloudy-day) cloudy-day)
(check-expect (draw-wipers (make-windshield empty 0 0 #true 27) RAIN-EXAMPLE-CANVAS)
              (place-image (rotate 90 wiper-image) 250 280
                           (place-image (rotate 90 wiper-image) 710 280 RAIN-EXAMPLE-CANVAS)))
(check-expect (draw-windshield-and-drop dry-windshield) RAIN-EXAMPLE-CANVAS)
(check-expect
 (draw-windshield-and-drop (make-windshield (list (make-raindrop 100 50 3)) 0 0 #false 0))
 (place-image drop-image 100 50 RAIN-EXAMPLE-CANVAS))
(check-expect (draw-rain-streaks 0 10 cloudy-day) cloudy-day)
(check-expect (draw-rain-streaks 1 0 cloudy-day)
              (place-image rain-streak 137 79 cloudy-day))
(check-expect (draw-rain-streaks 1 40 cloudy-day)
              (place-image rain-streak 137 19 cloudy-day))
(check-expect (draw-windshield dry-windshield) (overlay RAIN-EXAMPLE-CANVAS cloudy-day))
(check-expect
 (draw-windshield (make-windshield (list (make-raindrop 100 50 3)) 0 0 #false 0))
 (overlay (place-image drop-image 100 50 RAIN-EXAMPLE-CANVAS) cloudy-day))
(check-expect (draw-rain-streaks 0 0 RECIPE-COCKPIT) RECIPE-COCKPIT)

;; The standard terrain compatibility module deliberately performs no I/O.
(check-expect (terrain-ready? MAP-ORIGIN) #false)
(check-expect (render-terrain AIRCRAFT-LEVEL MAP-ORIGIN RECIPE-COCKPIT) RECIPE-COCKPIT)
(check-expect (render-scenery-credit RECIPE-COCKPIT MAP-ORIGIN) RECIPE-COCKPIT)
(check-expect (equal? (update-terrain! AIRCRAFT-LEVEL MAP-ORIGIN) (void)) #true)


;; Direct examples of shared control, angle and scene-dispatch functions.
(check-expect (with-controls AIRCRAFT-LEVEL 5 -8 80)
              (make-aircraft POSITION-ORIGIN 1000 140 0 5 -8 0 80))
(check-expect (handle-windshield-key dry-windshield "up") dry-windshield)
(check-expect (windshield-wipers (handle-windshield-key dry-windshield "v")) #true)
(check-expect (angle-within-turn 370) 10)
(check-expect (angle-within-turn -370) -10)
(check-expect (signed-angle 180) -180)
(check-expect (signed-angle 350) -10)
(check-expect (flight-scene-aircraft RECIPE-COMPLETION) AIRCRAFT-LEVEL)
(check-expect (flight-scene-aircraft CRASH-EXAMPLE) AIRCRAFT-LEVEL)
(check-expect (flight-scene-aircraft PARKED-VIEW) (flight-view-aircraft PARKED-VIEW))
(check-expect (control-flight-scene RECIPE-COMPLETION "w") RECIPE-COMPLETION)
(check-expect (advance-flight-scene RECIPE-COMPLETION-FINAL) RECIPE-COMPLETION-FINAL)
(check-expect (image-width (draw-flight-scene RECIPE-COMPLETION)) 320)
(check-expect (aircraft-altitude (constrain-to-ground AIRCRAFT-CLIMBING)) 0)
(check-expect (aircraft-vspeed (constrain-to-ground AIRCRAFT-CLIMBING)) 0)

;; Layout and request tests reuse completed synthetic map fixtures.
(check-expect (option-position 0) (make-posn 1761/4 1257/4))
(check-expect (menu-route-square INITIAL-MENU #true) (make-route-square 16 321 217))
(check-expect (menu-route-square INITIAL-MENU #false) (make-route-square 1047 321 217))
(check-expect (render-route-tile #false MAP-ORIGIN MAP-ORIGIN 12 100)
              (square 100 "solid" (make-color 15 21 27)))
(check-expect (image-width (menu-foreground-at-size 320 200 1/4)) 320)
(check-expect (eq? (menu-download ROUTE-TEST-MENU #true) (menu-departure-download ROUTE-TEST-MENU)) #true)
(check-expect (eq? (ensure-download ROUTE-TEST-MENU #false) (menu-arrival-download ROUTE-TEST-MENU)) #true)
(check-expect (same-map-view? ROUTE-TEST-POINTS ROUTE-TEST-POINTS #true) #true)
(check-expect (same-map-view? ROUTE-TEST-POINTS (menu-points ROUTE-TEST-ZOOMED) #true) #false)
(check-expect (menu-tick (with-menu-map ROUTE-TEST-MENU ROUTE-TEST-POINTS #false #false))
              (menu-tick ROUTE-TEST-MENU))

;; Rain drops and wipers: drops drift outward and fall, wipers clear what they touch.

(check-random (new-drop 0)
              (make-raindrop (+ 30 (random 900)) (+ 10 (random 250)) (+ 2 (random 4))))
(check-random (new-drop 5)
              (make-raindrop (+ 30 (random 900)) (+ 10 (random 250)) (+ 2 (random 4))))
(check-expect (advance-drop (make-raindrop 100 20 2)) (make-raindrop 99 22 2))
(check-expect (advance-drop (make-raindrop 480 50 4)) (make-raindrop 481 54 4))
(check-expect (drop-visible? (make-raindrop 0 100 3)) #false)
(check-expect (drop-visible? (make-raindrop 959 279 3)) #true)
(check-expect (wiper-angle 0) 0)
(check-expect (wiper-angle 27) 90)
(check-expect (wiper-angle 63) 90)
(check-expect (wipers-moving? (make-windshield empty 0 0 #false 0)) #false)
(check-expect (wipers-moving? (make-windshield empty 0 0 #true 0)) #true)
(check-expect (wipers-moving? (make-windshield empty 0 0 #false 20)) #true)
(check-expect (wiped-by? (make-raindrop 250 130 3) 250 27) #true)
(check-expect (wiped-by? (make-raindrop 250 130 3) 250 0) #false)
(check-expect (wiped-by? (make-raindrop 250 230 3) 250 27) #false)
(check-expect (wipe-drops empty 27) empty)
(check-expect
 (wipe-drops (list (make-raindrop 250 130 3)
                   (make-raindrop 710 130 3)
                   (make-raindrop 480 100 3)) 27)
 (list (make-raindrop 480 100 3)))
(check-expect (wiper-angle 45) 150)

;; Preserve the remaining rain/wiper cases from the original suite.
(check-expect (advance-drop (make-raindrop 200 100 3)) (make-raindrop 199 103 3))
(check-expect (advance-drop (make-raindrop 700 100 5)) (make-raindrop 701 105 5))
(check-expect (drop-visible? (make-raindrop 100 100 3)) #true)
(check-expect (drop-visible? (make-raindrop 100 280 3)) #false)
(check-expect (wiped-by? drop-in-sweep 250 27) #true)
(check-expect (wiped-by? drop-outside-sweep 250 27) #false)
(check-expect (wipers-moving? dry-windshield) #false)
(check-expect (wipers-moving? (toggle-wipers dry-windshield)) #true)
(check-expect (draw-wipers dry-windshield RECIPE-COCKPIT) RECIPE-COCKPIT)
(check-expect (draw-windshield-and-drop dry-windshield) (rectangle 960 540 "solid" "transparent"))
(check-expect (draw-windshield dry-windshield) cloudy-day)

(check-expect (paint-flames 0 RECIPE-COCKPIT) RECIPE-COCKPIT)
(check-expect (first (flame-shape 10 20 1/2)) (make-posn 0 20))