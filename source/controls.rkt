;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname controls) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #t ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Date: 23.11.2026
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Filename: controls.rkt
; Purpose: converts keyboard input into aircraft pitch, roll and throttle settings, will drive the simulation in main, based on the instrumnets and physics. 

(require sludges)
(require 2htdp/universe)
(require "model.rkt")
(require "windshield_rain.rkt")

;; DATA DEFINITIONS
;; Aircraft, Position, Degree and Throttle are declared in model.rkt.
;; An Aircraft is
;; (make-aircraft Position Number Number Degree Number Number Number Throttle).
;; A Position is (make-Position Number Number Degree), with X east and Y north
;; in metres. Its heading agrees with the aircraft heading.
;; A Degree is a Number in [0, 360); a Throttle is an Integer in [0, 100].
;; Altitude is in metres; airspeed and vertical speed are in metres/second.
;; Positive pitch means nose-up; positive roll means right bank, in degrees.
;; KeyEvent is supplied by universe; other inputs and outputs are built-in types.
;; Existing structs are imported rather than redeclared as incompatible types.

;; CONTROL STEPS
(define PITCH-STEP 1)
(define ROLL-STEP 2)
(define THROTTLE-STEP 5)

;; Modified state variables: none. Each function returns a new Aircraft value
;; without mutating the original or advancing physics. No function is recursive,
;; so no termination argument is needed.

(: with-controls (Aircraft Number Number Throttle -> Aircraft))
;; Replaces the control values while preserving the flight state.
(define (with-controls plane pitch roll throttle)
  (make-aircraft (aircraft-position plane)
                 (aircraft-altitude plane)
                 (aircraft-airspeed plane)
                 (aircraft-heading plane)
                 pitch
                 roll
                 (aircraft-vspeed plane)
                 throttle))

(: set-pitch (Aircraft Number -> Aircraft))
;; Sets pitch in degrees. A positive change pitches the nose up.
(define (set-pitch plane pitch)
  (with-controls plane pitch (aircraft-roll plane) (aircraft-throttle plane)))

(: set-roll (Aircraft Number -> Aircraft))
;; Sets roll in degrees. A positive change rolls the aircraft to the right.
(define (set-roll plane roll)
  (with-controls plane (aircraft-pitch plane) roll (aircraft-throttle plane)))

(: set-throttle (Aircraft Integer -> Aircraft))
;; Sets integer power percent, limited to [0, 100], preserving all other fields.
;; Integer input preserves the model's integer Throttle type.
(define (set-throttle plane percentage)
  (with-controls plane (aircraft-pitch plane) (aircraft-roll plane)
                 (max 0 (min 100 percentage))))

(: handle-key (Aircraft KeyEvent -> Aircraft))
;; Arrows change pitch by 1 degree or roll by 2 degrees per keyboard event.
;; W/S change throttle by 5%; Space zeros pitch and roll, preserving throttle.
;; Settings persist after release. Holding a key uses operating-system repeat.
;; Unrecognised keys return the aircraft unchanged. Physics determines changes
;; in airspeed, heading, altitude and vertical speed after these control inputs.
(define (handle-key plane key)
  (cond
    [(key=? key "up") (set-pitch plane (+ (aircraft-pitch plane) PITCH-STEP))]
    [(key=? key "down") (set-pitch plane (- (aircraft-pitch plane) PITCH-STEP))]
    [(key=? key "right") (set-roll plane (+ (aircraft-roll plane) ROLL-STEP))]
    [(key=? key "left") (set-roll plane (- (aircraft-roll plane) ROLL-STEP))]
    [(or (key=? key "w") (key=? key "W"))
     (set-throttle plane (+ (aircraft-throttle plane) THROTTLE-STEP))]
    [(or (key=? key "s") (key=? key "S"))
     (set-throttle plane (- (aircraft-throttle plane) THROTTLE-STEP))]
    [(key=? key " ") (with-controls plane 0 0 (aircraft-throttle plane))]
    [else plane]))


(: handle-windshield-key (Windshield KeyEvent -> Windshield))
;; V toggles the wipers. R toggles between dry glass and medium rain.
(define (handle-windshield-key glass key)
  (cond
    [(or (key=? key "v") (key=? key "V")) (toggle-wipers glass)]
    [(or (key=? key "r") (key=? key "R"))
     (set-rain-strength glass (if (zero? (windshield-strength glass)) 2 0))]
    [else glass]))

(provide set-pitch set-roll set-throttle handle-key handle-windshield-key)
