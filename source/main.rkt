;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname main) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #f ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: main.rkt
; Date: 23.11.2026
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: contains the main program logic, manages the world state,
;          and coordinates the physics engine with the simulation.
; Purpose: launches the cockpit, advances physics and handles keyboard controls.

#|
===============================================================================================
;; BIG RED WARNING THIS PROGRAM REQUIRES ADVANCED STUDENT AS IT MAKES USE OF LAMBDA FUNCTIONS.
===============================================================================================
|#

(require sludges)
(require 2htdp/universe)
(require "model.rkt")
(require "physics.rkt")
(require "render.rkt")
(require "controls.rkt")
(require "crash.rkt")
(require "crash-audio.rkt")

;; DATA DEFINITIONS
;; Aircraft and its Position structure are declared in model.rkt.
;; An Aircraft is
;; (make-aircraft Position Number Number Degree Number Number Number Throttle).
;; A Position is (make-Position Number Number Degree), with X east and Y north
;; in metres. Degree is a Number in [0, 360); Throttle is an Integer in [0, 100].
;; Altitude is metres, speeds are metres/second, and pitch and roll are degrees.
;; An Airframe (the type of plane) is declared in model.rkt.
;; A FlightView stores the current aircraft, its fixed airframe, the viewport
;; dimensions, and whether the aircraft is still on its takeoff roll.
(define-struct flight-view ([aircraft Aircraft] [airframe Airframe]
                           [width Integer] [height Integer] [grounded? Boolean]))

;; A FlightScene is a takeoff roll, airborne flight, or crash sequence.
(define-type FlightScene (mixed FlightView Crash))

;; INITIAL CONDITIONS
;; Position heading must agree with the aircraft heading.
(define INITIAL-POSITION (make-Position 0 0 0))
(define INITIAL-ALTITUDE 1000)   ; metres
(define INITIAL-THROTTLE 50)     ; percent
(define INITIAL-GROUND-AIRCRAFT (make-aircraft INITIAL-POSITION 0 0 0 0 0 0 0))
(define GROUND-PITCH-LIMIT 12)   ; degrees of nose-up rotation before liftoff

(: initial-aircraft (Airframe -> Aircraft))
;; Creates a standard airborne aircraft for a plane type: level, heading north,
;; at INITIAL-ALTITUDE and flying at the plane type's cruise speed.
(define (initial-aircraft plane-type)
  (make-aircraft INITIAL-POSITION
                 INITIAL-ALTITUDE
                 (airframe-cruise-speed plane-type)
                 0       ;heading: north
                 0       ;pitch: level attitude
                 0       ;roll: wings level
                 0       ;vertical speed in metres/second
                 INITIAL-THROTTLE))

(check-expect (initial-aircraft BOEING-737)
              (make-aircraft INITIAL-POSITION 1000 140 0 0 0 0 50))
(check-expect (aircraft-airspeed (initial-aircraft CESSNA-172))
              (airframe-cruise-speed CESSNA-172))

;; INITIAL-CONDITION : Aircraft
;; Standard airborne airliner, kept for tests and other modules.
(define INITIAL-CONDITION (initial-aircraft BOEING-737))

;; DT : Number
;; Advances 1/30 second of simulated flight per tick, requesting 30 ticks/second.
(define DT (/ 1 30))

;; Modified state variables: none. Handlers return updated values and big-bang
;; replaces the current world with each handler's result.
;; These functions are non-recursive, so no termination arguments are needed.

(: update-world (Airframe Aircraft -> Aircraft))
;; Advances an aircraft of the given plane type by one fixed physics
;; timestep, preserving control settings.
(define (update-world plane-type plane)
  (step-aircraft plane-type plane DT))

(define INITIAL_POSITION (make-degree-coordinate 0 0))
(: ground-reached? (Aircraft -> Boolean))
;; Reports whether the aircraft is at or below flat ground level.
(define (ground-reached? plane)
  (<= (aircraft-altitude plane) 0))


;; EXECUTABLE INPUT/OUTPUT EXAMPLES
(define FREEFALL-EXAMPLE
  (make-aircraft INITIAL-POSITION 1000 0 0 0 0 0 0))
  
;; From rest with no thrust or lift, one tick applies gravitational acceleration.
(check-within
 (update-world BOEING-737 FREEFALL-EXAMPLE)
 (make-aircraft INITIAL-POSITION
                (- 1000 (* 9.80665 DT DT))
                (* 9.80665 DT)
                0 0 0 (- (* 9.80665 DT)) 0)
 0.000001)
(check-expect (ground-reached? INITIAL-CONDITION) #false)
(check-expect (ground-reached? INITIAL-GROUND-AIRCRAFT) #true)
(check-expect
 (ground-reached? (make-aircraft INITIAL-POSITION -1 0 0 0 0 0 0))
 #true)

;; START SIMULATOR
(: initial-flight-view (Airframe Integer Integer -> FlightView))
;; Starts the chosen airframe at rest on the ground in the given viewport.
(define (initial-flight-view plane-type width height)
  (make-flight-view INITIAL-GROUND-AIRCRAFT plane-type width height #true))

(: resize-flight (FlightView Integer Integer -> FlightView))
;; Changes the viewport dimensions and preserves the in-flight aircraft state.
(define (resize-flight flight width height)
  (make-flight-view (flight-view-aircraft flight) (flight-view-airframe flight)
                    width height (flight-view-grounded? flight)))

(: advance-flight (FlightView -> FlightView))
;; Applies the ground constraint until the physics produces positive altitude.
(define (advance-flight flight)
  (local [(define plane-type (flight-view-airframe flight))
          (define plane (flight-view-aircraft flight))
          (define grounded? (flight-view-grounded? flight))
          (define next
            (if grounded? (step-ground-aircraft plane-type plane DT)
                (update-world plane-type plane)))]
    (make-flight-view next plane-type (flight-view-width flight) (flight-view-height flight)
                      (and grounded? (ground-reached? next)))))

(: control-flight (FlightView KeyEvent -> FlightView))
;; Applies flight controls. During the takeoff roll, the wheels keep the wings
;; level and limit how far the nose can rotate.
(define (control-flight flight key)
  (local [(define grounded? (flight-view-grounded? flight))
          (define controlled (handle-key (flight-view-aircraft flight) key))
          (define plane
            (if grounded?
                (set-pitch (set-roll controlled 0)
                           (max 0 (min GROUND-PITCH-LIMIT (aircraft-pitch controlled))))
                controlled))]
    (make-flight-view plane (flight-view-airframe flight)
                      (flight-view-width flight) (flight-view-height flight) grounded?)))

(: draw-flight (FlightView -> Image))
;; Renders the current aircraft's instruments in the fullscreen viewport.
(define (draw-flight flight)
  (render-cockpit-to-fit (flight-view-aircraft flight)
                         (flight-view-width flight) (flight-view-height flight)))

(: flight-ended? (FlightView -> Boolean))
;; Detects ground contact after the aircraft has been airborne.
(define (flight-ended? flight)
  (and (not (flight-view-grounded? flight))
       (ground-reached? (flight-view-aircraft flight))))

(define PARKED-VIEW (initial-flight-view CESSNA-172 960 540))
(define ROTATION-VIEW
  (make-flight-view (make-aircraft INITIAL-POSITION 0 42 0 8 0 0 100) CESSNA-172 960 540 #true))
(check-expect (flight-ended? (advance-flight PARKED-VIEW)) #false)
(check-expect (flight-view-aircraft (control-flight PARKED-VIEW "right")) INITIAL-GROUND-AIRCRAFT)
(check-expect (flight-view-grounded? (advance-flight ROTATION-VIEW)) #false)
(check-expect (flight-ended? (make-flight-view INITIAL-GROUND-AIRCRAFT CESSNA-172 960 540 #false))
              #true)

(: advance-flight-scene (FlightScene -> FlightScene))
;; Steps the flight or crash animation. Ground contact freezes the last
;; airborne view and starts the sound once, on the transition.
(define (advance-flight-scene scene)
  (if (crash? scene)
      (advance-crash scene (current-milliseconds))
      (local [(define next (advance-flight scene))]
        (if (flight-ended? next)
            (local [(define impact (make-crash (flight-view-aircraft next) (draw-flight scene)
                                             (current-milliseconds) 0))]
              (begin (play-crash-sound) impact))
            next))))

(: control-flight-scene (FlightScene KeyEvent -> FlightScene))
;; Applies flight controls during the takeoff roll and in the air.
(define (control-flight-scene scene key)
  (if (crash? scene) scene (control-flight scene key)))

(: draw-flight-scene (FlightScene -> Image))
;; Draws the cockpit or the current frame of the crash sequence.
(define (draw-flight-scene scene)
  (if (crash? scene) (draw-crash scene) (draw-flight scene)))

(: flight-scene-aircraft (FlightScene -> Aircraft))
;; Returns the live aircraft or its final state at ground contact.
(define (flight-scene-aircraft scene)
  (if (crash? scene) (crash-aircraft scene) (flight-view-aircraft scene)))

(: start-flight (Airframe -> Aircraft))
;; Opens the fullscreen cockpit and returns the final aircraft on exit.
(define (start-flight plane-type)
  (flight-scene-aircraft
   (big-bang (initial-flight-view plane-type 960 540)
     (name (string-append "Flight simulator - " (airframe-name plane-type)))
     (display-mode 'fullscreen resize-flight)
     (on-tick advance-flight-scene DT)
     (on-key (lambda (flight key)
               (if (key=? key "escape")
                   (stop-with flight)
                   (control-flight-scene flight key))))
     (to-draw draw-flight-scene)
     (close-on-stop #true))))

(provide INITIAL-CONDITION DT)
(provide initial-aircraft update-world ground-reached? start-flight)
(provide FlightView flight-view? flight-view-aircraft
         initial-flight-view resize-flight advance-flight control-flight
         draw-flight flight-ended?)
(provide FlightScene advance-flight-scene control-flight-scene
         draw-flight-scene flight-scene-aircraft)
