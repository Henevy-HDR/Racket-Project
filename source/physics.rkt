;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-intermediate-lambda-reader.ss" "lang")((modname physics) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #f #t none #f ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: physics.rkt
; Date: 12 Nov 2026
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: contains the aircraft's physics calculations and updates
;          its state based on physical forces and elapsed time.
; TODO: validate the physics model and test its integration.

(require math)
(require sludges)

(require "model.rkt")

#|
FLIGHT SIMULATOR: PHYSICS ENGINE

This module updates the aircraft's physical state using the eight fields
specified in the proposal: position (X/Y), altitude, airspeed, heading,
pitch, roll, vertical speed, and throttle. The caller supplies an Airframe
(the type of plane), an Aircraft and elapsed time (dt); step-aircraft
returns a new Aircraft after applying a simplified airborne, still-air
flight model.

Constants of the environment (gravity, air density) are defined here.
Numbers that depend on the type of plane (mass, thrust, wing area, drag
and lift coefficients, stall angle) come from the Airframe argument, so the
same functions simulate any plane defined in model.rkt.

Helper functions calculate thrust from throttle, drag and lift from
airspeed, and lift coefficient from angle of attack, including approximate
stall behavior. These forces determine horizontal and vertical acceleration;
velocity, altitude, heading, and X/Y position are then updated over dt.

Pitch, roll, and throttle remain as supplied by the caller. Distances are
measured in metres, speeds in m/s, throttle ranges from 0 to 100, and aircraft
angles are expressed in degrees (converted to radians for trigonometry).

This module performs ONLY physics calculations -- it should stay this way btw.
|#



; 1. PHYSICAL CONSTANTS
; Properties of the environment, shared by every type of plane.

(define GRAVITY 9.80665)
;; GRAVITY : Number
;; Gravitational acceleration in m/s2.

(define AIR-DENSITY 1.225)
;; AIR-DENSITY : Number
;; Constant sea-level air density in kg/m3.

(define STALL-FADE-WIDTH (/ (* 15 pi) 180))
;; STALL-FADE-WIDTH : Number
;; Additional angle over which post-stall lift fades.

(define MIN-TURN-SPEED 1.0)
;; MIN-TURN-SPEED : Number
;; Horizontal speed in m/s below which heading is held fixed.

; 2. AIRCRAFT DATA

;; A Throttle is an Integer in [0, 100] (defined in model.rkt).
;; An Airframe describes a type of plane (defined in model.rkt);
;; examples: BOEING-737, CESSNA-172, SR-71.

(define-type Airspeed (number-from 0))
;; An Airspeed is a non-negative Number in m/s.

;; MEMO:
;; An Aircraft is a
;; (make-aircraft Position Number Airspeed Number Number Number Number Throttle).
;; position: local X (east) and Y (north), measured in metres.
;; altitude: height in metres.
;; airspeed: total air-relative speed, measured in m/s.
;; heading: clockwise from north, in degrees [0, 360).
;; pitch: nose angle above the horizon, in degrees.
;; roll: right-bank angle, in degrees.
;; vspeed: vertical velocity in m/s; positive means climbing.
;; throttle: engine setting from 0 to 100.
;; Airspeed must be at least the absolute value of vspeed.

(define INITIAL-AIRCRAFT
  (make-aircraft (make-Position 0 0 0) 1000 140 0 0 0 0 50))
;; INITIAL-AIRCRAFT : Aircraft
;; Example airborne aircraft for tests and integration.


; 3. FORCE CALCULATIONS

; a. Thrust Calculations
(: calculate-thrust (Airframe Throttle -> Number))
;; Computes the engine thrust of a plane type from throttle percent.

(define-header (calculate-thrust BOEING-737 50)
  (/ (airframe-max-thrust BOEING-737) 2))
(define-template (calculate-thrust plane-type throttle)
  (...throttle...airframe-max-thrust...))

(define (calculate-thrust plane-type throttle)
  (* (airframe-max-thrust plane-type) (/ throttle 100)))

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

; b. Drag Calculations

(: calculate-drag (Airframe Airspeed -> Number))
;; Computes zero-lift aerodynamic drag of a plane type in newtons.

(define-header (calculate-drag BOEING-737 0) 0)
(define-template (calculate-drag plane-type airspeed)
  (...airspeed...AIR-DENSITY...airframe-drag-coefficient...
   ...airframe-wing-area...))

(define (calculate-drag plane-type airspeed)
  (* 0.5 AIR-DENSITY (airframe-drag-coefficient plane-type)
     (airframe-wing-area plane-type) (sqr airspeed)))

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

(: calculate-induced-drag (Airframe Airspeed Number -> Number))
;; Computes induced drag of a plane type from airspeed and lift coefficient.

(define-header (calculate-induced-drag BOEING-737 0 0.5) 0)
(define-template (calculate-induced-drag plane-type airspeed lift-coefficient)
  (...airspeed...lift-coefficient...airframe-induced-drag-factor...))

(define (calculate-induced-drag plane-type airspeed lift-coefficient)
  (* 0.5 AIR-DENSITY (airframe-wing-area plane-type) (sqr airspeed)
     (airframe-induced-drag-factor plane-type) (sqr lift-coefficient)))

(check-within (calculate-induced-drag BOEING-737 0 0.5) 0 0.001)
(check-within (calculate-induced-drag BOEING-737 10 0) 0 0.001)
(check-within (calculate-induced-drag BOEING-737 20 0.5)
              (* 4 (calculate-induced-drag BOEING-737 10 0.5)) 0.001)
(check-within (calculate-induced-drag SR-71 10 0.5)
              (* 0.5 AIR-DENSITY 167 100 0.23 0.25) 0.001)

(: calculate-total-drag (Airframe Airspeed Number -> Number))
;; Adds zero-lift drag and induced drag of a plane type in newtons.

(define-header (calculate-total-drag BOEING-737 0 0.5) 0)
(define-template (calculate-total-drag plane-type airspeed lift-coefficient)
  (...calculate-drag...calculate-induced-drag...))

(define (calculate-total-drag plane-type airspeed lift-coefficient)
  (+ (calculate-drag plane-type airspeed)
     (calculate-induced-drag plane-type airspeed lift-coefficient)))

(check-within (calculate-total-drag BOEING-737 0 0.5) 0 0.001)
(check-within (calculate-total-drag BOEING-737 10 0)
              (calculate-drag BOEING-737 10) 0.001)
(check-within (calculate-total-drag CESSNA-172 30 0.4)
              (+ (calculate-drag CESSNA-172 30)
                 (calculate-induced-drag CESSNA-172 30 0.4))
              0.001)

; c. Lift Calculations

(: calculate-lift (Airframe Airspeed Number -> Number))
;; Computes signed aerodynamic lift of a plane type in newtons.

(define-header (calculate-lift BOEING-737 0 0.5) 0)
(define-template (calculate-lift plane-type airspeed lift-coefficient)
  (...airspeed...lift-coefficient...AIR-DENSITY...airframe-wing-area...))

(define (calculate-lift plane-type airspeed lift-coefficient)
  (* 0.5 AIR-DENSITY (sqr airspeed)
     lift-coefficient (airframe-wing-area plane-type)))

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

; d. Lift Coefficient Calculations

(: calculate-angle-of-attack (Number Number -> Number))
;; Computes angle of attack from pitch and flight-path angles.
;; Both inputs and output are in radians. Full rotations preserve the angle.

(define-header (calculate-angle-of-attack 0.2 0.1) 0.1)
(define-template (calculate-angle-of-attack pitch flight-path)
  (...pitch...flight-path...pi...round...))

(define (calculate-angle-of-attack pitch flight-path)
  (local [(define difference (- pitch flight-path))
          (define turn (* 2 pi))]
    (- difference (* turn (round (/ difference turn))))))

(check-within (calculate-angle-of-attack 0.2 0.1) 0.1 0.001)
(check-within (calculate-angle-of-attack (+ (* 2 pi) 0.2) 0.1) 0.1 0.001)
(check-within (calculate-angle-of-attack (- 0.2 (* 2 pi)) 0.1) 0.1 0.001)

(: stalled? (Airframe Number -> Boolean))
;; Tests whether the absolute angle of attack reaches the stall angle
;; of a plane type.

(define-header (stalled? BOEING-737 0) #false)
(define-template (stalled? plane-type aoa)
  (...aoa...airframe-critical-aoa...))

(define (stalled? plane-type aoa)
  (>= (abs aoa) (airframe-critical-aoa plane-type)))

(check-expect (stalled? BOEING-737 0) #false)
(check-expect (stalled? BOEING-737 (airframe-critical-aoa BOEING-737)) #true)
(check-expect (stalled? BOEING-737 (- (airframe-critical-aoa BOEING-737))) #true)
;; 17 degrees stalls the Boeing 737 (15) but not the SR-71 (18).
(check-expect (stalled? BOEING-737 (/ (* 17 pi) 180)) #true)
(check-expect (stalled? SR-71 (/ (* 17 pi) 180)) #false)

(: calculate-lift-coefficient (Airframe Number -> Number))
;; Approximates the lift coefficient of a plane type from angle of attack
;; in radians. Lift is linear before stall and fades after the stall angle.
;; These coefficients are illustrative, not calibrated aircraft data.

(define-header (calculate-lift-coefficient BOEING-737 0)
  (airframe-zero-aoa-lift BOEING-737))
(define-template (calculate-lift-coefficient plane-type aoa)
  (...aoa...airframe-zero-aoa-lift...airframe-lift-slope...
   ...airframe-critical-aoa...STALL-FADE-WIDTH...))

(define (calculate-lift-coefficient plane-type aoa)
  (local
    [(define zero-lift (airframe-zero-aoa-lift plane-type))
     (define slope (airframe-lift-slope plane-type))
     (define critical (airframe-critical-aoa plane-type))]
    (if (stalled? plane-type aoa)
        (* (+ zero-lift
              (* slope (max (- critical) (min critical aoa))))
           (max 0 (- 1 (/ (- (abs aoa) critical)
                          STALL-FADE-WIDTH))))
        (+ zero-lift (* slope aoa)))))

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


; 4. MOTION CALCULATIONS

; a. Unit and Angle Calculations

(: degrees-to-radians (Number -> Number))
;; Converts an angle in degrees to radians.

(define-header (degrees-to-radians 180) pi)
(define-template (degrees-to-radians degrees)
  (...degrees...pi...))

(define (degrees-to-radians degrees)
  (* degrees (/ pi 180)))

(check-within (degrees-to-radians 180) pi 0.001)
(check-within (degrees-to-radians 90) (/ pi 2) 0.001)

(: radians-to-degrees (Number -> Number))
;; Converts an angle in radians to degrees.

(define-header (radians-to-degrees pi) 180)
(define-template (radians-to-degrees radians)
  (...radians...pi...))

(define (radians-to-degrees radians)
  (* radians (/ 180 pi)))

(check-within (radians-to-degrees pi) 180 0.001)

(: normalize-heading (Number -> Number))
;; Normalizes heading in degrees to [0, 360).

(define-header (normalize-heading 370) 10)
(define-template (normalize-heading heading)
  (...heading...floor...))

(define (normalize-heading heading)
  (- heading (* 360 (floor (/ heading 360)))))

(check-within (normalize-heading 370) 10 0.001)
(check-within (normalize-heading -90) 270 0.001)
(check-within (normalize-heading 360) 0 0.001)

; b. Velocity Calculations

(: calculate-horizontal-speed (Airspeed Number -> Number))
;; Calculates horizontal speed from airspeed and vertical speed.
;; Assumes horizontal motion follows the current heading.

(define-header (calculate-horizontal-speed 5 3) 4)
(define-template (calculate-horizontal-speed airspeed vspeed)
  (...airspeed...vspeed...sqrt...))

(define (calculate-horizontal-speed airspeed vspeed)
  (sqrt (max 0 (- (sqr airspeed) (sqr vspeed)))))

(check-within (calculate-horizontal-speed 5 3) 4 0.001)
(check-within (calculate-horizontal-speed 10 0) 10 0.001)
(check-within (calculate-horizontal-speed 5 5) 0 0.001)

(: calculate-flight-path-angle (Airspeed Number -> Number))
;; Computes flight-path angle in radians from airspeed and vspeed.
;; Returns zero when airspeed is zero.

(define-header (calculate-flight-path-angle 10 0) 0)
(define-template (calculate-flight-path-angle airspeed vspeed)
  (...airspeed...vspeed...asin...))

(define (calculate-flight-path-angle airspeed vspeed)
  (if (= airspeed 0)
      0
      (asin (max -1 (min 1 (/ vspeed airspeed))))))

(check-within (calculate-flight-path-angle 10 0) 0 0.001)
(check-within (calculate-flight-path-angle 10 10) (/ pi 2) 0.001)
(check-within (calculate-flight-path-angle 10 -10) (- (/ pi 2)) 0.001)

(: calculate-acceleration (Airframe Number Number -> Number))
;; Computes the acceleration of a plane type from a forward and an
;; opposing force. Returns acceleration in m/s2.

(define-header (calculate-acceleration BOEING-737 200000 100000)
  (/ 100000 (airframe-mass BOEING-737)))
(define-template (calculate-acceleration plane-type forward opposing)
  (...forward...opposing...airframe-mass...))

(define (calculate-acceleration plane-type forward opposing)
  (/ (- forward opposing) (airframe-mass plane-type)))

(check-within (calculate-acceleration BOEING-737 100000 0)
              (/ 100000 (airframe-mass BOEING-737)) 0.001)
(check-within (calculate-acceleration BOEING-737 100000 100000) 0 0.001)
(check-within (calculate-acceleration BOEING-737 50000 100000)
              (/ -50000 (airframe-mass BOEING-737)) 0.001)
;; The same force accelerates a lighter plane more.
(check-within (calculate-acceleration CESSNA-172 1111 0) 1 0.001)

(: calculate-horizontal-acceleration
   (Airframe Number Number Number Number Number Number -> Number))
;; Computes acceleration along the horizontal direction of travel.
;; Inputs: plane type, thrust, drag, lift (N), pitch, roll and
;; flight-path (rad).

(define-header (calculate-horizontal-acceleration BOEING-737 100000 50000 0 0 0 0)
  (/ 50000 (airframe-mass BOEING-737)))
(define-template (calculate-horizontal-acceleration
                  plane-type thrust drag lift pitch roll flight-path)
  (...plane-type...thrust...drag...lift...pitch...roll...flight-path...))

(define (calculate-horizontal-acceleration
         plane-type thrust drag lift pitch roll flight-path)
  (calculate-acceleration
   plane-type
   (* thrust (cos pitch))
   (+ (* drag (cos flight-path))
      (* lift (cos roll) (sin flight-path)))))

(check-within (calculate-horizontal-acceleration BOEING-737 100000 50000 0 0 0 0)
              (/ 50000 (airframe-mass BOEING-737)) 0.001)
(check-within (calculate-horizontal-acceleration BOEING-737 0 0 0 0 0 0) 0 0.001)
(check-within (calculate-horizontal-acceleration CESSNA-172 2222 1111 0 0 0 0)
              1 0.001)

(: calculate-vertical-acceleration
   (Airframe Number Number Number Number Number Number -> Number))
;; Computes vertical acceleration from thrust, drag, lift and weight.
;; Inputs: plane type, thrust, drag, lift (N), pitch, roll and
;; flight-path (rad).

(define-header (calculate-vertical-acceleration BOEING-737 0 0 0 0 0 0)
  (- GRAVITY))
(define-template (calculate-vertical-acceleration
                  plane-type thrust drag lift pitch roll flight-path)
  (...plane-type...thrust...drag...lift...pitch...roll...flight-path...
   ...GRAVITY...))

(define (calculate-vertical-acceleration
         plane-type thrust drag lift pitch roll flight-path)
  (- (calculate-acceleration
      plane-type
      (+ (* thrust (sin pitch))
         (* lift (cos roll) (cos flight-path)))
      (* drag (sin flight-path)))
     GRAVITY))

(check-within (calculate-vertical-acceleration BOEING-737 0 0 0 0 0 0)
              (- GRAVITY) 0.001)
(check-within (calculate-vertical-acceleration
               BOEING-737 0 0 (* (airframe-mass BOEING-737) GRAVITY) 0 0 0)
              0 0.001)
;; Lift equal to weight holds level flight for any plane type.
(check-within (calculate-vertical-acceleration
               SR-71 0 0 (* (airframe-mass SR-71) GRAVITY) 0 0 0)
              0 0.001)

(: calculate-turn-rate (Airframe Number Number Number -> Number))
;; Computes heading change in radians/s of a plane type from horizontal
;; speed, lift and roll (radians). Turns are suspended near zero speed.

(define-header (calculate-turn-rate BOEING-737 100 0 0) 0)
(define-template (calculate-turn-rate plane-type horizontal-speed lift roll)
  (...horizontal-speed...lift...roll...MIN-TURN-SPEED...airframe-mass...))

(define (calculate-turn-rate plane-type horizontal-speed lift roll)
  (if (< horizontal-speed MIN-TURN-SPEED)
      0
      (/ (* lift (sin roll))
         (* (airframe-mass plane-type) horizontal-speed))))

(check-within (calculate-turn-rate BOEING-737 100 100000 0) 0 0.001)
(check-expect (> (calculate-turn-rate BOEING-737 100 100000 0.2) 0) #true)
(check-within (calculate-turn-rate BOEING-737 0 100000 0.2) 0 0.001)
;; The same lift turns a lighter plane faster.
(check-expect (> (calculate-turn-rate CESSNA-172 100 100000 0.2)
                 (calculate-turn-rate BOEING-737 100 100000 0.2))
              #true)

; c. State Update Calculations

(: update-airspeed (Airspeed Number Number -> Airspeed))
;; Advances a non-negative speed component with acceleration and time.
;; The aircraft's total airspeed is recomputed from its velocity components.

(define-header (update-airspeed 50 2 0.5) 51)
(define-template (update-airspeed speed acceleration dt)
  (...speed...acceleration...dt...))

(define (update-airspeed speed acceleration dt)
  (max 0 (+ speed (* acceleration dt))))

(check-within (update-airspeed 50 2 0.5) 51 0.001)
(check-within (update-airspeed 50 -4 0.5) 48 0.001)
(check-within (update-airspeed 2 -5 1) 0 0.001)

(: update-vertical-speed (Number Number Number -> Number))
;; Advances vertical speed with vertical acceleration and time.

(define-header (update-vertical-speed 5 -2 1) 3)
(define-template (update-vertical-speed vspeed acceleration dt)
  (...vspeed...acceleration...dt...))

(define (update-vertical-speed vspeed acceleration dt)
  (+ vspeed (* acceleration dt)))

(check-within (update-vertical-speed 5 -2 1) 3 0.001)
(check-within (update-vertical-speed 0 (- GRAVITY) 1)
              (- GRAVITY) 0.001)

(: update-altitude (Number Number Number -> Number))
;; Advances altitude from vertical speed and elapsed time.
;; Terrain collision handling belongs to the world simulation.

(define-header (update-altitude 100 5 2) 110)
(define-template (update-altitude altitude vspeed dt)
  (...altitude...vspeed...dt...))

(define (update-altitude altitude vspeed dt)
  (+ altitude (* vspeed dt)))

(check-within (update-altitude 100 5 2) 110 0.001)
(check-within (update-altitude 100 -5 2) 90 0.001)

(: update-heading (Number Number Number -> Number))
;; Advances heading (degrees) using turn rate (radians/s) and time.

(define-header (update-heading 350 (/ pi 18) 2) 10)
(define-template (update-heading heading turn-rate dt)
  (...heading...turn-rate...dt...normalize-heading...))

(define (update-heading heading turn-rate dt)
  (normalize-heading (+ heading (* (radians-to-degrees turn-rate) dt))))

(check-within (update-heading 350 (/ pi 18) 2) 10 0.001)
(check-within (update-heading 30 0 1) 30 0.001)

(: update-position (Position Number Number Number -> Position))
;; Updates local X (east) and Y (north) position in metres.
;; Heading is in degrees; horizontal speed is in m/s.
;; Stores the supplied heading in the returned Position.

(define-header (update-position (make-Position 0 0 0) 10 0 1)
  (make-Position 0 10 0))
(define-template (update-position position horizontal-speed heading dt)
  (...Position-x...Position-y...horizontal-speed...heading...dt...))

(define (update-position position horizontal-speed heading dt)
  (make-Position
   (+ (Position-x position)
      (* horizontal-speed (sin (degrees-to-radians heading)) dt))
   (+ (Position-y position)
      (* horizontal-speed (cos (degrees-to-radians heading)) dt))
   heading))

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


; 5. AIRCRAFT PHYSICS STEP

(: step-aircraft (Airframe Aircraft Number -> Aircraft))
;; Computes the aircraft's next state from the type of plane, its current
;; state and elapsed time in seconds. Returns a new Aircraft.
;; Pitch, roll and throttle are controlled by the caller.
;; Uses semi-implicit Euler integration of velocity and position.

(define-header (step-aircraft BOEING-737 INITIAL-AIRCRAFT 0)
  INITIAL-AIRCRAFT)
(define-template (step-aircraft plane-type aircraft dt)
  (...plane-type...
   ...aircraft-position...aircraft-altitude...aircraft-airspeed...
   ...aircraft-heading...aircraft-pitch...aircraft-roll...
   ...aircraft-vspeed...aircraft-throttle...
   ...calculate-thrust...calculate-total-drag...calculate-lift...
   ...calculate-horizontal-acceleration...calculate-vertical-acceleration...
   ...update-airspeed...update-vertical-speed...update-position...))

(define (step-aircraft plane-type aircraft dt)
  (local
    [(define speed (aircraft-airspeed aircraft))
     (define vspeed (aircraft-vspeed aircraft))
     (define horizontal-speed (calculate-horizontal-speed speed vspeed))
     (define flight-path (calculate-flight-path-angle speed vspeed))
     (define pitch (degrees-to-radians (aircraft-pitch aircraft)))
     (define roll (degrees-to-radians (aircraft-roll aircraft)))
     (define aoa (calculate-angle-of-attack pitch flight-path))
     (define lift-coefficient (calculate-lift-coefficient plane-type aoa))
     (define lift (calculate-lift plane-type speed lift-coefficient))
     (define thrust (calculate-thrust plane-type (aircraft-throttle aircraft)))
     (define drag (calculate-total-drag plane-type speed lift-coefficient))
     (define horizontal-acceleration
       (calculate-horizontal-acceleration
        plane-type thrust drag lift pitch roll flight-path))
     (define vertical-acceleration
       (calculate-vertical-acceleration
        plane-type thrust drag lift pitch roll flight-path))
     (define next-horizontal-speed
       (update-airspeed horizontal-speed horizontal-acceleration dt))
     (define next-vspeed
       (update-vertical-speed vspeed vertical-acceleration dt))
     (define next-speed
       (sqrt (+ (sqr next-horizontal-speed) (sqr next-vspeed))))
     (define next-heading
       (update-heading (aircraft-heading aircraft)
                       (calculate-turn-rate plane-type horizontal-speed lift roll)
                       dt))]
    (make-aircraft
     (update-position (aircraft-position aircraft)
                      next-horizontal-speed next-heading dt)
     (update-altitude (aircraft-altitude aircraft) next-vspeed dt)
     next-speed
     next-heading
     (aircraft-pitch aircraft)
     (aircraft-roll aircraft)
     next-vspeed
     (aircraft-throttle aircraft)
    )
  )
)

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

(: step-ground-aircraft (Airframe Aircraft Number -> Aircraft))
;; Steps a level-wing aircraft from altitude and vertical speed zero. Keeps
;; the airborne result if it lifts off, or keeps only its horizontal motion.
(define (step-ground-aircraft plane-type aircraft dt)
  (local [(define next (step-aircraft plane-type aircraft dt))]
    (if (> (aircraft-altitude next) 0)
        next
        (make-aircraft (aircraft-position next)
                       0
                       (calculate-horizontal-speed (aircraft-airspeed next)
                                                   (aircraft-vspeed next))
                       (aircraft-heading next)
                       (aircraft-pitch next)
                       (aircraft-roll next)
                       0
                       (aircraft-throttle next)))))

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


; 6. MODULE EXPORTS

(provide INITIAL-AIRCRAFT)
(provide step-aircraft step-ground-aircraft)
