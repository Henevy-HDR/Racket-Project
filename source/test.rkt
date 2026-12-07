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
                  pick-points-takeoff pick-points-landing pick-points-center pick-points-zoom
                  pick-points-altering-takeoff-map?))
(require "mapping.rkt")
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
   make-cloud-group advance-cloud make-cloud-world cloud-world-clouds))

(require/expose "windshield_rain.rkt"
  (make-windshield windshield-beads on-glass? wiper-angle
   make-glass-bead wipe-beads))

(require/expose "crash.rkt"
  (crash-cockpit crash-started-at crash-tick GAME-OVER-TICK))

(require/expose "launcher-menu.rkt"
  (make-menu menu-tick menu-size menu-foreground menu-departure-download menu-arrival-download))

(require/expose "main.rkt"
  (INITIAL-POSITION make-flight-view flight-view-grounded?
   flight-view-departure flight-view-arrival flight-view-map-image
   update-flight-map make-tile-request flight-view-glass flight-view-clouds
   with-flight-state safe-touchdown? at-destination? completed-landing?))


;; Terrain test helpers: only private definitions needed by the checks.
(require (only-in racket/base [car terrain-first] [cdr terrain-rest]
                  string->bytes/utf-8 open-input-bytes))
(require (only-in racket/draw read-bitmap))
(require (only-in net/base64 base64-decode))
(require (only-in "terrain-data.rkt" make-tile terrain-steps read-elevation lake-mask water-cell?))
(require/expose "terrain-data.rkt" (color->elevation elevation-url))
(require/expose "terrain.rkt"
  (make-location map-location tile-at tiles-around wrapped-difference
   make-world-position aircraft-camera zoom render-radius tile-count terrain-color cell-color
   grid-index edge-samples edge-sample-offset edge-sample-index))
(require (only-in "render-engine.rkt" make-vec3 make-camera make-face make-mesh render-scene))
(require/expose "render-engine.rkt"
  (make-vertex vertex-depth vertex-x vertex-y project clip in-front? camera-transform
   width height horizon-y focal-length collect-pieces piece-color piece-points outside-view? mesh-batches visible-piece
   clip-edge outside-screen? face-values))
(require (only-in racket/base make-parallel-thread-pool parallel-thread-pool-close))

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

(define example-left-cloud (make-moving-cloud "cloud" -1 0))
(define example-right-cloud (make-moving-cloud "defined" 1 150))
(check-expect (cloud-scale-at 0) 1/100)
(check-expect (cloud-scale-at 150) 1)
(check-expect (cloud-scale-at 200) 1)
(check-expect (moving-cloud-x example-left-cloud) 480)
(check-expect (moving-cloud-x (make-moving-cloud "cloud" -1 150)) 0)
(check-expect (moving-cloud-x example-right-cloud) 960)
(check-expect (make-cloud-group "defined" 2 1)
              (list (make-moving-cloud "defined" -1 0)
                    (make-moving-cloud "defined" 1 0)))
(check-expect (make-cloud-group "cloud" 1 -1)
              (list (make-moving-cloud "cloud" -1 0)))
(check-expect (moving-cloud-age (advance-cloud example-left-cloud)) 1)
(check-expect (cloud-animation-tick (make-cloud-world empty 10 #true #false))
              (make-cloud-world empty 10 #true #false))
(check-expect (cloud-animation-tick (make-cloud-world empty 10 #false #false))
              (make-cloud-world empty 9 #false #false))
(check-expect (cloud-world-clouds (cloud-animation-key start-cloud-world "r")) empty)
(check-expect (cloud-world-stopped (cloud-animation-key start-cloud-world "escape")) #true)
(check-expect (cloud-animation-key start-cloud-world "x") start-cloud-world)

;; WINDSHIELD WATER AND WIPER DEMO (windshield_rain.rkt)

(check-expect (windshield-frame (windshield-tick (make-windshield empty 7 2 #true #false 0 #false))) 7)
(check-expect (windshield-wipers (windshield-key start-windshield "w")) #true)
(check-expect (windshield-strength (windshield-key start-windshield "3")) 3)
(check-expect (windshield-beads (windshield-key start-windshield "r")) empty)
(check-expect (windshield-stopped (windshield-key start-windshield "escape")) #true)
(check-expect (windshield-key start-windshield "x") start-windshield)
(check-expect (on-glass? 480 100) #false)
(check-expect (on-glass? 300 100) #true)
(check-expect (wiper-angle 0) 0)
(check-expect (wiper-angle 45) 150)
(check-expect (wiper-angle 90) 0)

(define bead-in-sweep (make-glass-bead 250 120 1 0 100 30 empty 0))
(define bead-outside-sweep (make-glass-bead 330 120 1 0 100 30 empty 0))
(check-expect (wipe-beads (list bead-in-sweep bead-outside-sweep) 27)
              (list bead-outside-sweep))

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

;; ROUTE PICKER

(define ROUTE-TEST-TILE (square 256 "solid" "white"))

(: with-route-test-tile (Menu -> Menu))
;; Installs an already loaded tile so route selection can run offline.
(define (with-route-test-tile menu)
  (make-menu (menu-tick menu) (menu-width menu) (menu-height menu)
             (menu-size menu) (menu-foreground menu) (menu-points menu)
             (delay/strict ROUTE-TEST-TILE) (delay/strict ROUTE-TEST-TILE)))

;; At 1920 × 1080, the maps start at (70, 433) and (1557, 433), with 293-pixel sides.
(define ROUTE-TEST-MENU (with-route-test-tile (resize-menu INITIAL-MENU 1920 1080)))

;; Existing downloads must survive ticks; a pending tile cannot be used or replaced.
(define ROUTE-PENDING-DOWNLOAD (delay ROUTE-TEST-TILE))
(define ROUTE-PENDING-MENU
  (make-menu 0 (menu-width ROUTE-TEST-MENU) (menu-height ROUTE-TEST-MENU)
             (menu-size ROUTE-TEST-MENU) (menu-foreground ROUTE-TEST-MENU)
             (menu-points ROUTE-TEST-MENU) ROUTE-PENDING-DOWNLOAD
             (delay/strict ROUTE-TEST-TILE)))
(check-expect (menu-tick (advance-menu ROUTE-PENDING-MENU)) 1)
(check-expect (menu-points (browse-menu-map ROUTE-PENDING-MENU "right"))
              (menu-points ROUTE-PENDING-MENU))
(check-expect (menu-points (select-menu-point ROUTE-PENDING-MENU 170 533))
              (menu-points ROUTE-PENDING-MENU))
(check-expect (image-width (render-menu ROUTE-PENDING-MENU)) 1920)
(check-expect (eq? (menu-departure-download (advance-menu ROUTE-PENDING-MENU))
                   ROUTE-PENDING-DOWNLOAD) #true)
(check-expect (promise-forced? ROUTE-PENDING-DOWNLOAD) #false)
(check-expect (menu-tick (advance-menu ROUTE-TEST-MENU)) 1)
(check-expect (menu-points (advance-menu ROUTE-TEST-MENU)) (menu-points ROUTE-TEST-MENU))
(check-expect (select-menu-point ROUTE-TEST-MENU 16 321) ROUTE-TEST-MENU)
(check-expect (select-menu-point ROUTE-TEST-MENU 363 533) ROUTE-TEST-MENU)
(check-expect (select-menu-point (resize-menu INITIAL-MENU 1920 1080) 170 533)
              (resize-menu INITIAL-MENU 1920 1080))

(define ROUTE-TEST-SELECTED
  (select-menu-point (select-menu-point ROUTE-TEST-MENU 170 533) 1757 583))
(define ROUTE-TEST-POINTS (menu-points ROUTE-TEST-SELECTED))
(define ROUTE-TEST-DEPARTURE (pick-points-takeoff ROUTE-TEST-POINTS))
(define ROUTE-TEST-ARRIVAL (pick-points-landing ROUTE-TEST-POINTS))
(define ROUTE-TEST-ZOOM (pick-points-zoom ROUTE-TEST-POINTS #true))

(check-within (get-tile-pixel-remainder ROUTE-TEST-DEPARTURE ROUTE-TEST-ZOOM)
              (make-posn (* 256 100/293) (* 256 100/293)) 0.0001)
(check-within (get-tile-pixel-remainder ROUTE-TEST-ARRIVAL ROUTE-TEST-ZOOM)
              (make-posn (* 256 200/293) (* 256 150/293)) 0.0001)
(check-expect (crop 170 533 1 1 (render-menu ROUTE-TEST-SELECTED))
              (square 1 "solid" "red"))
(check-expect (crop 1757 583 1 1 (render-menu ROUTE-TEST-SELECTED))
              (square 1 "solid" "red"))

(define ROUTE-TEST-PANNED (browse-menu-map ROUTE-TEST-SELECTED "right"))
(define ROUTE-TEST-ZOOMED (browse-menu-map ROUTE-TEST-PANNED "+"))
(define ROUTE-TEST-VIEW-TILE
  (coordinates->tile-columns (pick-points-center ROUTE-TEST-POINTS #true) ROUTE-TEST-ZOOM))
(check-expect (coordinates->tile-columns (pick-points-center (menu-points ROUTE-TEST-PANNED) #true)
                                         ROUTE-TEST-ZOOM)
              (make-posn (add1 (posn-x ROUTE-TEST-VIEW-TILE)) (posn-y ROUTE-TEST-VIEW-TILE)))
(check-expect (pick-points-zoom (menu-points ROUTE-TEST-ZOOMED) #true) (add1 ROUTE-TEST-ZOOM))
(check-expect (pick-points-zoom (menu-points (browse-menu-map ROUTE-TEST-ZOOMED "-")) #true)
              ROUTE-TEST-ZOOM)
(check-within (map (lambda (menu) (pick-points-takeoff (menu-points menu)))
                   (list ROUTE-TEST-PANNED ROUTE-TEST-ZOOMED))
              (list ROUTE-TEST-DEPARTURE ROUTE-TEST-DEPARTURE) 0.0001)
(check-within (map (lambda (menu) (pick-points-landing (menu-points menu)))
                   (list ROUTE-TEST-PANNED ROUTE-TEST-ZOOMED))
              (list ROUTE-TEST-ARRIVAL ROUTE-TEST-ARRIVAL) 0.0001)
(check-expect (crop 170 533 1 1 (render-menu (with-route-test-tile ROUTE-TEST-PANNED)))
              (square 1 "solid" "white"))

(define ROUTE-TEST-LABELED-MENU (render-menu (resize-menu ROUTE-TEST-MENU 1280 800)))
(check-expect (crop 16 281 217 40 ROUTE-TEST-LABELED-MENU)
              (place-image/align (text "Departure *" 20 "white") 217/2 32 "center" "bottom"
                                 (rectangle 217 40 "solid" "black")))
(check-expect (crop 1047 281 217 40 ROUTE-TEST-LABELED-MENU)
              (place-image/align (text "Arrival" 20 "white") 217/2 32 "center" "bottom"
                                 (rectangle 217 40 "solid" "black")))

;; Independent views: C switches the active panel without invalidating tiles.
(define ROUTE-TEST-SWITCHED (browse-menu-map ROUTE-TEST-SELECTED "c"))
(define ROUTE-TEST-ARRIVAL-PANNED (browse-menu-map ROUTE-TEST-SWITCHED "left"))
(define ROUTE-TEST-ARRIVAL-ZOOMED (browse-menu-map ROUTE-TEST-ARRIVAL-PANNED "+"))
(check-expect (pick-points-altering-takeoff-map? (menu-points ROUTE-TEST-SWITCHED)) #false)
(check-expect (pick-points-altering-takeoff-map?
               (menu-points (browse-menu-map ROUTE-PENDING-MENU "C"))) #false)
(check-expect (eq? (menu-departure-download ROUTE-TEST-SWITCHED)
                   (menu-departure-download ROUTE-TEST-SELECTED)) #true)
(check-expect (eq? (menu-arrival-download ROUTE-TEST-SWITCHED)
                   (menu-arrival-download ROUTE-TEST-SELECTED)) #true)
(check-expect (menu-departure-download ROUTE-TEST-PANNED) #false)
(check-expect (eq? (menu-arrival-download ROUTE-TEST-PANNED)
                   (menu-arrival-download ROUTE-TEST-SELECTED)) #true)
(check-expect (menu-arrival-download ROUTE-TEST-ARRIVAL-PANNED) #false)
(check-expect (eq? (menu-departure-download ROUTE-TEST-ARRIVAL-PANNED)
                   (menu-departure-download ROUTE-TEST-SELECTED)) #true)
(check-within (pick-points-center (menu-points ROUTE-TEST-PANNED) #false)
              (pick-points-center ROUTE-TEST-POINTS #false) 0.000001)
(check-within (pick-points-center (menu-points ROUTE-TEST-ARRIVAL-PANNED) #true)
              (pick-points-center ROUTE-TEST-POINTS #true) 0.000001)
(check-expect (pick-points-zoom (menu-points ROUTE-TEST-ARRIVAL-ZOOMED) #true) ROUTE-TEST-ZOOM)
(check-expect (pick-points-zoom (menu-points ROUTE-TEST-ARRIVAL-ZOOMED) #false) (add1 ROUTE-TEST-ZOOM))
(check-expect (coordinates->tile-columns (pick-points-center (menu-points ROUTE-TEST-ARRIVAL-PANNED) #false)
                                         ROUTE-TEST-ZOOM)
              (make-posn (sub1 (posn-x ROUTE-TEST-VIEW-TILE)) (posn-y ROUTE-TEST-VIEW-TILE)))
;; A loaded arrival tile can be clicked even while the departure tile is pending.
(define ROUTE-PENDING-ARRIVAL-SELECTED (select-menu-point ROUTE-PENDING-MENU 1757 583))
(check-within (pick-points-landing (menu-points ROUTE-PENDING-ARRIVAL-SELECTED))
              ROUTE-TEST-ARRIVAL 0.000001)
(check-expect (promise-forced? ROUTE-PENDING-DOWNLOAD) #false)
;; Clicking an independently zoomed arrival map uses its own tile and zoom.
(define ROUTE-ARRIVAL-CLICKED
  (select-menu-point (with-route-test-tile ROUTE-TEST-ARRIVAL-ZOOMED) 1757 583))
(check-within (get-tile-pixel-remainder (pick-points-landing (menu-points ROUTE-ARRIVAL-CLICKED))
                                        (add1 ROUTE-TEST-ZOOM))
              (make-posn (* 256 200/293) (* 256 150/293)) 0.0001)
(check-within (pick-points-takeoff (menu-points ROUTE-ARRIVAL-CLICKED))
              ROUTE-TEST-DEPARTURE 0.000001)

;; MAP TILES AND ZOOM (mapping.rkt)

(define TESTP (make-degree-coordinate 11.3465 44.4942)) ; test Position
(define DISTP (make-Position 0 0 0)) ; test distance
(check-expect (position->tile-url DISTP TESTP 15)
              "https://tile.openstreetmap.org/15/17416/11852.png")
(check-expect
 (position->tile-url DISTP (make-degree-coordinate 180 -90) 15)
 "https://tile.openstreetmap.org/15/0/32767.png")
;; Zoom 19 holds to about 38.6 m. Doubling altitude then drops one level
;; through the middle of the range, with zoom 0 at the widest scale.
(check-expect (map altitude->zoom
                   (list -1 0 38 39 250 500 1000 2000 4000 8000
                         10000 100000 100000000))
              (list 19 19 19 18 16 15 14 13 12 11 10 7 0))

;; Haversine distance and arrival radius (all offline).
(define ARRIVAL-TEST-A (make-degree-coordinate 0 0))
(define ARRIVAL-TEST-B (make-degree-coordinate 0.001 0))
(check-within (distance-to-point ARRIVAL-TEST-A ARRIVAL-TEST-B) 111.194927 0.001)
(check-within (distance-to-point ARRIVAL-TEST-B ARRIVAL-TEST-A) 111.194927 0.001)
(check-expect (has_aircraft_arrived? ARRIVAL-TEST-A ARRIVAL-TEST-A 0) #true)
(check-expect (has_aircraft_arrived? ARRIVAL-TEST-A ARRIVAL-TEST-B 100) #false)
(check-expect (has_aircraft_arrived? ARRIVAL-TEST-A ARRIVAL-TEST-B 120) #true)
(check-expect (has_aircraft_arrived? ARRIVAL-TEST-A ARRIVAL-TEST-B
                                    (distance-to-point ARRIVAL-TEST-A ARRIVAL-TEST-B)) #true)
(check-within (distance-to-point (make-degree-coordinate 179.999 0)
                                 (make-degree-coordinate -179.999 0)) 222.389853 0.001)
(check-within (distance-to-point ARRIVAL-TEST-A (make-degree-coordinate 180 0)) 20015086.796 0.01)
;; Eastward distance at 46 degrees north retains the cosine correction.
(define ARRIVAL-TEST-LUGANO (make-degree-coordinate 8.96 46.01))
(check-within (distance-to-point ARRIVAL-TEST-LUGANO
                                 (distance->degree-coord (make-Position 1000 0 0) ARRIVAL-TEST-LUGANO))
              1000 2)
(check-within (coordinates->tile-columns-raw ARRIVAL-TEST-A 2) (make-posn 2 2) 0.000001)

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

;; The cockpit uses the selected departure tile at local position (0, 0).
(define ROUTE-TEST-FLIGHT
  (initial-route-flight-view CESSNA-172 960 540 ROUTE-TEST-DEPARTURE ROUTE-TEST-ARRIVAL))
(check-within (flight-view-departure ROUTE-TEST-FLIGHT) ROUTE-TEST-DEPARTURE 0.0001)
(check-within (flight-view-arrival (advance-flight ROUTE-TEST-FLIGHT)) ROUTE-TEST-ARRIVAL 0.0001)
(define ROUTE-TEST-COCKPIT-ZOOM (altitude->zoom 0))
;; Leave the promise unforced so a wrong tile key cannot start a real download.
(define ROUTE-TEST-COCKPIT-TILE
  (make-tile-request (position->tile-url INITIAL-POSITION ROUTE-TEST-DEPARTURE
                                         ROUTE-TEST-COCKPIT-ZOOM)
                     (delay #false) (box ROUTE-TEST-TILE)))
(check-expect
 (flight-view-map-image
  (update-flight-map
   (make-flight-view (flight-view-aircraft ROUTE-TEST-FLIGHT) CESSNA-172 960 540
                     #true ROUTE-TEST-COCKPIT-TILE map-area
                     (flight-view-departure ROUTE-TEST-FLIGHT)
                     (flight-view-arrival ROUTE-TEST-FLIGHT)
                     start-cloud-world dry-windshield)))
 (render-map (add_marker_to_map ROUTE-TEST-DEPARTURE 0 ROUTE-TEST-COCKPIT-ZOOM ROUTE-TEST-TILE)))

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


;; GEOGRAPHIC TERRAIN (terrain-data.rkt)

(check-within (color->elevation (make-color 128 100 128)) 100.5 0.00001)
(check-within (color->elevation (make-color 127 255 0)) -1 0.00001)
(check-expect (elevation-url (make-tile 11 100 200))
              "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/11/100/200.png")

;; Embedded 256 x 256 PNG fixture; every pixel encodes 100.5 m.
;; No disk access, network request, or additional fixture file is needed.
(define TERRAIN-PNG
  (base64-decode (string->bytes/utf-8
   (string-append
    "iVBORw0KGgoAAAANSUhEUgAAAQAAAAEACAYAAABccqhmAAACYElEQVR42u3UMQEAAAjDMMQiZM7B"
    "AA7IEQM9WukM8FOJAAYAGABgAIABAAYAGABgAIABAAYAGABgAIABAAYAGABgAIABAAYAGABgAIAB"
    "AAYAGABgAIABAAYAGABgAIABAAYAGABgAIABAAYAGABgAIABgAGIAAYAGABgAIABAAYAGABgAIAB"
    "AAYAGABgAIABAAYAGABgAIABAAYAGABgAIABAAYAGABgAIABAAYAGABgAIABAAYAGABgAIABAAYA"
    "GABgAIABgAGIAAYAGABgAIABAAYAGABgAIABAAYAGABgAIABAAYAGABgAIABAAYAGABgAIABAAYA"
    "GABgAIABAAYAGABgAIABAAYAGABgAIABAAYAGABgAIABgAEIAQYAGABgAIABAAYAGABgAIABAAYA"
    "GABgAIABAAYAGABgAIABAAYAGABgAIABAAYAGABgAIABAAYAGABgAIABAAYAGABgAIABAAYAGABg"
    "AIABgAEABgAYAGAAgAEABgAYAGAAgAEABgAYAGAAgAEABgAYAGAAgAEABgAYAGAAgAEABgAYAGAA"
    "gAEABgAYAGAAgAEABgAYAGAAgAEABgAYAGAAgAGAAQAGABgAYACAAQAGABgAYACAAQAGABgAYACA"
    "AQAGABgAYACAAQAGABgAYACAAQAGABgAYACAAQAGABgAYACAAQAGABgAYACAAQAGABgAYACAAYAB"
    "AAYAGABgAIABAAYAGABgAIABAAYAGABgAIABAAYAGABgAIABAAYAGABgAIABAAYAGABgAIABAAYA"
    "GABgAIABAAYAGABgAIABAJcFjwkjzgy2EiwAAAAASUVORK5CYII="))))
;; Use the same image conversion as bitmap/url, but from an offline PNG.
(define TERRAIN-HEIGHTS
  (read-elevation (rotate 0 (read-bitmap (open-input-bytes TERRAIN-PNG) 'png))))
(check-expect (vector-length TERRAIN-HEIGHTS) (* (add1 terrain-steps) (add1 terrain-steps)))
(check-within (vector-ref TERRAIN-HEIGHTS 0) 100.5 0.00001)
(check-expect (andmap (lambda (h) (< (abs (- h 100.5)) 0.00001))
                      (vector->list TERRAIN-HEIGHTS)) #true)
(check-error (read-elevation (rectangle 1 1 "solid" "red")))
(check-error (color->elevation (make-color 128 100 128 0)))

;; GEOGRAPHIC TERRAIN (terrain.rkt)

;; These expectations follow the configured zoom and radius.
(define TERRAIN-HALF (/ tile-count 2))
(define TERRAIN-CENTRE (make-location (+ TERRAIN-HALF 0.5) (+ TERRAIN-HALF 0.5)))
(check-expect (tile-at (map-location (make-degree-coordinate 0 0)))
              (make-tile zoom TERRAIN-HALF TERRAIN-HALF))
(check-expect (length (tiles-around TERRAIN-CENTRE)) (sqr (+ (* 2 render-radius) 1)))
(check-expect (first (tiles-around TERRAIN-CENTRE)) (tile-at TERRAIN-CENTRE))
(check-within (wrapped-difference 0.25 (- tile-count 0.25)) 0.5 0.00001)
(define TERRAIN-PROJECTED (project (make-vertex 0 0 100)))
(check-expect (list (terrain-first TERRAIN-PROJECTED) (terrain-rest TERRAIN-PROJECTED))
              (list (/ width 2) horizon-y))
(check-expect (clip (list (make-vertex 0 0 -10) (make-vertex 1 0 -10) (make-vertex 0 1 -10))) empty)
(check-expect (andmap in-front?
                     (clip (list (make-vertex 0 0 -10) (make-vertex 1 0 10) (make-vertex 0 1 10))))
              #true)
(define TERRAIN-CAMERA (camera-transform (aircraft-camera AIRCRAFT-LEVEL 0)))
(define TERRAIN-WORLD (make-world-position AIRCRAFT-LEVEL (make-degree-coordinate 0 0)))
(define TERRAIN-NORTH (TERRAIN-CAMERA (TERRAIN-WORLD TERRAIN-HALF (- TERRAIN-HALF 0.1) 0)))
(check-expect (> (vertex-depth TERRAIN-NORTH) 0) #true)
(check-within (vertex-x TERRAIN-NORTH) 0 0.00001)

;; GENERIC RENDER ENGINE (render-engine.rkt)
;; No geographic data or aircraft state is needed for these checks.
(define ENGINE-STRAIGHT (camera-transform (make-camera (make-vec3 0 0 0) 0 0 0)))
(define ENGINE-EAST (camera-transform (make-camera (make-vec3 0 0 0) 90 0 0)))
(define ENGINE-PITCH (camera-transform (make-camera (make-vec3 0 0 0) 0 90 0)))
(define ENGINE-ROLL (camera-transform (make-camera (make-vec3 0 0 0) 0 0 90)))
(check-within (vertex-depth (ENGINE-STRAIGHT (make-vec3 0 100 0))) 100 0.00001)
(check-within (vertex-depth (ENGINE-EAST (make-vec3 100 0 0))) 100 0.00001)
(check-within (vertex-depth (ENGINE-PITCH (make-vec3 0 0 100))) 100 0.00001)
(check-within (vertex-y (ENGINE-ROLL (make-vec3 100 100 0))) 100 0.00001)
(check-within (terrain-first (project (make-vertex 10 0 100)))
              (+ (/ width 2) (/ focal-length 10)) 0.00001)
;; Mesh rejection must retain triangles crossing the screen or near plane.
(check-expect (outside-view? (list (make-vertex 0 0 -10) (make-vertex 1 0 1))) #true)
(check-expect (outside-view? (list (make-vertex -1000 0 100) (make-vertex -900 0 100))) #true)
(check-expect (outside-view? (list (make-vertex 1000 0 100) (make-vertex 900 0 100))) #true)
(check-expect (outside-view? (list (make-vertex 0 1000 100) (make-vertex 0 900 100))) #true)
(check-expect (outside-view? (list (make-vertex 0 -1000 100) (make-vertex 0 -900 100))) #true)
(check-expect (outside-view? (list (make-vertex -1000 0 100) (make-vertex 1000 0 100))) #false)
(check-expect (outside-view? (list (make-vertex 0 0 -10) (make-vertex 0 0 100))) #false)

;; Palette anchors, interpolation and shading limits.
(check-expect (terrain-color 0 0) (list 91 129 74))
(check-expect (terrain-color 1800 0) (list 144 157 106))
(check-expect (terrain-color 2800 0) (list 151 145 132))
(check-expect (terrain-color 3600 0) (list 239 242 244))
(check-expect (terrain-color 1150 0) (list 118 143 90))
(check-expect (terrain-color 0 -150) (list 81 119 64))
(check-expect (terrain-color 4000 900) (list 255 255 255))
;; An isolated mesh should render into an image of the configured dimensions.
(define ENGINE-TRIANGLE
  (make-mesh (vector (make-vec3 -10 100 -10) (make-vec3 10 100 -10) (make-vec3 0 100 10))
        (list (make-face 0 1 2 (list 255 0 0)))))
(define ENGINE-BACKGROUND (rectangle width height "solid" "white"))
(define ENGINE-IMAGE
  (render-scene (list ENGINE-TRIANGLE) (make-camera (make-vec3 0 0 0) 0 0 0) ENGINE-BACKGROUND))
(check-expect (image-width ENGINE-IMAGE) width)
(check-expect (image-height ENGINE-IMAGE) height)
(check-expect (equal? ENGINE-IMAGE ENGINE-BACKGROUND) #false)

;; MULTICORE RENDERING: explicitly use two workers even if the configured
;; renderer is sequential. Overlapping triangles test equal-depth ordering.
(define ENGINE-BLUE-TRIANGLE
  (make-mesh (vector (make-vec3 -10 100 -10) (make-vec3 10 100 -10) (make-vec3 0 100 10))
        (list (make-face 0 1 2 (list 0 0 255)))))
(define ENGINE-OBJECTS (list ENGINE-TRIANGLE ENGINE-BLUE-TRIANGLE))
(define ENGINE-TEST-POOL (make-parallel-thread-pool 2))
(define ENGINE-SERIAL (collect-pieces ENGINE-OBJECTS ENGINE-STRAIGHT #false))
(define ENGINE-PARALLEL (collect-pieces ENGINE-OBJECTS ENGINE-STRAIGHT ENGINE-TEST-POOL))
(define ENGINE-PARALLEL-REPEAT (collect-pieces ENGINE-OBJECTS ENGINE-STRAIGHT ENGINE-TEST-POOL))
(define ENGINE-EMPTY (collect-pieces empty ENGINE-STRAIGHT ENGINE-TEST-POOL))
(define ENGINE-SINGLE (collect-pieces (list ENGINE-TRIANGLE) ENGINE-STRAIGHT ENGINE-TEST-POOL))
(parallel-thread-pool-close ENGINE-TEST-POOL)
(check-expect (length ENGINE-PARALLEL) 2)
(check-expect (equal? ENGINE-SERIAL ENGINE-PARALLEL) #true)
(check-expect (equal? ENGINE-PARALLEL ENGINE-PARALLEL-REPEAT) #true)
(check-expect ENGINE-EMPTY empty)
(check-expect (equal? ENGINE-SINGLE (list (first ENGINE-SERIAL))) #true)
(check-expect (> (first (piece-color (first ENGINE-PARALLEL)))
                 (first (piece-color (second ENGINE-PARALLEL)))) #true)


;; RENDERER REFINEMENT: combined rotation, cached projection, batching and lakes.
;; Expected coordinates were calculated using the three original rotations,
;; with nonzero heading, pitch, roll and camera translation.
(define ENGINE-COMBINED
  ((camera-transform (make-camera (make-vec3 7 -3 11) 32 -17 23))
   (make-vec3 25 38 2)))
(check-within (vertex-x ENGINE-COMBINED) -7.646966853039011 0.000001)
(check-within (vertex-y ENGINE-COMBINED) 1.4773483799421832 0.000001)
(check-within (vertex-depth ENGINE-COMBINED) 45.00379250366356 0.000001)

;; Fully visible faces reuse their cached projections. A triangle crossing
;; the near plane must still clip correctly even with a missing cached point.
(define ENGINE-FRONT-VERTICES
  (list (make-vertex -10 -10 100) (make-vertex 10 -10 100) (make-vertex 0 10 100)))
(define ENGINE-CACHED-POINTS (map project ENGINE-FRONT-VERTICES))
(check-expect (piece-points (visible-piece ENGINE-FRONT-VERTICES ENGINE-CACHED-POINTS (list 255 0 0)))
              ENGINE-CACHED-POINTS)
(define ENGINE-CROSS-VERTICES
  (list (make-vertex 0 0 1) (make-vertex 1 -1 10) (make-vertex -1 1 10)))
(check-expect (length (piece-points (visible-piece ENGINE-CROSS-VERTICES
                                                   (list #false (project (second ENGINE-CROSS-VERTICES))
                                                         (project (third ENGINE-CROSS-VERTICES)))
                                                   (list 255 0 0)))) 4)
(check-expect (visible-piece (list (make-vertex 0 0 1) (make-vertex 1 0 1) (make-vertex 0 1 1))
                             (list #false #false #false) (list 255 0 0)) #false)

;; Batches preserve input order and never exceed the configured job count.
(check-expect (mesh-batches empty 8) empty)
(check-expect (mesh-batches (list 1 2 3 4 5) 2) (list (list 1 2 3) (list 4 5)))
(check-expect (length (mesh-batches (build-list 81 (lambda (i) i)) 8)) 8)
(check-expect (foldr append empty (mesh-batches (build-list 81 (lambda (i) i)) 8))
              (build-list 81 (lambda (i) i)))
(define ENGINE-MANY (build-list 17 (lambda (i) (if (even? i) ENGINE-TRIANGLE ENGINE-BLUE-TRIANGLE))))
(define ENGINE-BATCH-POOL (make-parallel-thread-pool 2))
(define ENGINE-BATCHED (collect-pieces ENGINE-MANY ENGINE-STRAIGHT ENGINE-BATCH-POOL))
(parallel-thread-pool-close ENGINE-BATCH-POOL)
(check-expect (equal? ENGINE-BATCHED (collect-pieces ENGINE-MANY ENGINE-STRAIGHT #false)) #true)

;; Packed mask indexing and known geographic water/land cells. No networking.
(check-expect (water-cell? 1 0 0) #true)
(check-expect (water-cell? 1 1 0) #false)
(check-expect (water-cell? (expt 2 255) 15 15) #true)
(check-expect (water-cell? (lake-mask (make-tile 12 2150 1457)) 2 7) #true) ; Lugano
(check-expect (water-cell? (lake-mask (make-tile 12 2153 1457)) 8 8) #true) ; Como
(check-expect (water-cell? (lake-mask (make-tile 12 2146 1458)) 6 0) #true) ; Maggiore
(check-expect (water-cell? (lake-mask (make-tile 12 2149 1457)) 13 0) #false) ; Lugano city
(check-expect (lake-mask (make-tile 11 2150 1457)) 0)
(check-expect (lake-mask (make-tile 12 0 0)) 0)
(check-expect (cell-color 1 0 0 0 0) (list 48 104 146))
(check-expect (cell-color 0 0 0 1800 0) (terrain-color 1800 0))

;; READABILITY REFACTOR: named helpers preserve the previous geometry rules.
(check-expect (grid-index 0 0) 0)
(check-expect (grid-index terrain-steps terrain-steps) (sub1 (sqr (add1 terrain-steps))))
(check-expect (map edge-sample-offset (edge-samples 0)) (list 0 -1))
(check-expect (map edge-sample-index (edge-samples 0)) (list 0 terrain-steps))
(check-expect (map edge-sample-offset (edge-samples terrain-steps)) (list 1 0))
(check-expect (map edge-sample-index (edge-samples terrain-steps)) (list 0 terrain-steps))
(check-expect (face-values (make-face 2 0 1 (list 0 0 0)) (vector 10 20 30)) (list 30 10 20))
(check-expect (clip empty) empty)
(check-expect (length (clip-edge (make-vertex 0 0 1) (make-vertex 0 0 100))) 2)
(check-expect (length (clip-edge (make-vertex 0 0 100) (make-vertex 0 0 1))) 1)
(check-expect (outside-screen? (map project (list (make-vertex -1000 0 100)
                                                (make-vertex -900 0 100)))) #true)
(check-expect (outside-screen? ENGINE-CACHED-POINTS) #false)
