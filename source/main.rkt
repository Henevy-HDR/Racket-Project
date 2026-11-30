;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname main) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #f ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: main.rkt
; Date: 23.11.2026
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: contains the main program logic, manages the world state,
;          and coordinates the physics engine with the simulation.
; TODO: implement event handlers, world updates, and integration. (and add crash animation)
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

;; DATA DEFINITIONS
;; Aircraft and its Position structure are declared in model.rkt.
;; An Aircraft is
;; (make-aircraft Position Number Number Degree Number Number Number Throttle).
;; A Position is (make-Position Number Number Degree), with X east and Y north
;; in metres. Degree is a Number in [0, 360); Throttle is an Integer in [0, 100].
;; Altitude is metres, speeds are metres/second, and pitch and roll are degrees.
;; An Airframe (the type of plane) is declared in model.rkt.
;; The aircraft itself is the big-bang world; no additional struct is needed.
;; The Airframe never changes during a flight, so it is not part of the world:
;; start-flight receives it once and passes it to the physics on every tick.

;; INITIAL CONDITIONS
;; Position heading must agree with the aircraft heading.
(define INITIAL-POSITION (make-Position 0 0 0))
(define INITIAL-ALTITUDE 1000)   ; metres
(define INITIAL-THROTTLE 50)     ; percent

(: initial-aircraft (Airframe -> Aircraft))
;; Creates the starting aircraft for a plane type: level, heading north,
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
;; Default starting aircraft (the airliner), kept for tests and other modules.
(define INITIAL-CONDITION (initial-aircraft BOEING-737))

;; DT : Number
;; Advances 1/30 second of simulated flight per tick, requesting 30 ticks/second.
(define DT (/ 1 30))

;; Modified state variables: none. Handlers return aircraft values; big-bang
;; manages the current world by replacing it with each handler's result.
;; These functions are non-recursive, so no termination arguments are needed.

(: update-world (Airframe Aircraft -> Aircraft))
;; Advances an aircraft of the given plane type by one fixed physics
;; timestep, preserving control settings.
(define (update-world plane-type plane)
  (step-aircraft plane-type plane DT))

(define INITIAL_POSITION (make-degree-coordinate 0 0))
(: ground-reached? (Aircraft -> Boolean))
;; Ends the airborne simulation at or below zero altitude.
;; This is a stopping condition, not a takeoff or landing model.
(define (ground-reached? plane)
  (<= (aircraft-altitude plane) 0))


;; EXECUTABLE INPUT/OUTPUT EXAMPLES
(define FREEFALL-EXAMPLE
  (make-aircraft INITIAL-POSITION 1000 0 0 0 0 0 0))
(define GROUND-EXAMPLE
  (make-aircraft INITIAL-POSITION 0 0 0 0 0 0 0))
  
;; From rest with no thrust or lift, one tick applies gravitational acceleration.
(check-within
 (update-world BOEING-737 FREEFALL-EXAMPLE)
 (make-aircraft INITIAL-POSITION
                (- 1000 (* 9.80665 DT DT))
                (* 9.80665 DT)
                0 0 0 (- (* 9.80665 DT)) 0)
 0.000001)
(check-expect (ground-reached? INITIAL-CONDITION) #false)
(check-expect (ground-reached? GROUND-EXAMPLE) #true)
(check-expect
 (ground-reached? (make-aircraft INITIAL-POSITION -1 0 0 0 0 0 0))
 #true)

;; START SIMULATOR
(: start-flight (Airframe -> Aircraft))
;; Opens the cockpit for the given plane type, starting at its
;; initial-aircraft, and returns the aircraft when the flight ends.
;; Called by launcher.rkt after the player picks a plane; run launcher.rkt
;; (not this file) to play.
;; Arrows control pitch/roll, W/S control throttle, and Space levels attitude.
;; Close the window to finish; reaching ground level also stops physics updates (at the moment makes the program crash, definitely a TODO)
;; The lambda captures plane-type so that on-tick, which only passes the
;; world, still advances the physics of the chosen plane.
(define (start-flight plane-type)
  (big-bang (initial-aircraft plane-type)
    (name (string-append "Flight simulator - " (airframe-name plane-type)))
    (on-tick (lambda (plane) (update-world plane-type plane)) DT) ; tiki tiki phonk
    (on-key handle-key)
    (to-draw render-cockpit)
    (stop-when ground-reached?)))

(provide INITIAL-CONDITION DT)
(provide initial-aircraft update-world ground-reached? start-flight)