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
(require racket/class)
(require racket/gui/base)
(require racket/promise)

(require "model.rkt")
(require "physics.rkt")
(require "render.rkt")
(require "controls.rkt")
(require "crash.rkt")
(require "crash-audio.rkt")
(require "mapping.rkt")

;; DATA DEFINITIONS
;; Aircraft and its Position structure are declared in model.rkt.
;; An Aircraft is
;; (make-aircraft Position Number Number Degree Number Number Number Throttle).
;; A Position is (make-Position Number Number Degree), with X east and Y north
;; in metres. Degree is a Number in [0, 360); Throttle is an Integer in [0, 100].
;; Altitude is metres, speeds are metres/second, and pitch and roll are degrees.
;; An Airframe (the type of plane) is declared in model.rkt.
;; The worker puts the tile in the image box after a successful download.
(define-struct tile-request ([key String] [download (predicate promise?)] [image (predicate box?)]))

;; A FlightView stores the aircraft, airframe, viewport and current map state.
(define-struct flight-view ([aircraft Aircraft] [airframe Airframe]
                           [width Integer] [height Integer] [grounded? Boolean]
                           [map-request (mixed Boolean TileRequest)]
                           [map-image Image]))

;; A FlightScene is a takeoff roll, airborne flight, or crash sequence.
(define-type FlightScene (mixed FlightView Crash))

;; INITIAL CONDITIONS
;; Position heading must agree with the aircraft heading.
(define INITIAL-POSITION (make-Position 0 0 0))
;; All airframes start parked at zero altitude, airspeed, and throttle.
(define INITIAL-CONDITION (make-aircraft INITIAL-POSITION 0 0 0 0 0 0 0))

(: initial-aircraft (Airframe -> Aircraft))
;; Gives the selected airframe the shared parked starting state.
(define (initial-aircraft plane-type)
  INITIAL-CONDITION)

(check-expect (initial-aircraft BOEING-737)
              (make-aircraft INITIAL-POSITION 0 0 0 0 0 0 0))
(check-expect (initial-aircraft CESSNA-172) INITIAL-CONDITION)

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

(define MAP-ORIGIN (make-degree-coordinate 11.3465 44.4942))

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
(check-expect (ground-reached? FREEFALL-EXAMPLE) #false)
(check-expect (ground-reached? INITIAL-CONDITION) #true)
(check-expect
 (ground-reached? (make-aircraft INITIAL-POSITION -1 0 0 0 0 0 0))
 #true)

;; START SIMULATOR
(: initial-flight-view (Airframe Integer Integer -> FlightView))
;; Starts the chosen airframe at rest on the ground in the given viewport.
(define (initial-flight-view plane-type width height)
  (make-flight-view (initial-aircraft plane-type) plane-type width height #true #false map-area))

(: resize-flight (FlightView Integer Integer -> FlightView))
;; Changes the viewport dimensions and preserves the in-flight aircraft state.
(define (resize-flight flight width height)
  (make-flight-view (flight-view-aircraft flight) (flight-view-airframe flight)
                    width height (flight-view-grounded? flight)
                    (flight-view-map-request flight) (flight-view-map-image flight)))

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
                      (and grounded? (ground-reached? next))
                      (flight-view-map-request flight) (flight-view-map-image flight))))

(: control-flight (FlightView KeyEvent -> FlightView))
;; Applies flight controls. The wheels keep the wings level on the ground.
(define (control-flight flight key)
  (local [(define grounded? (flight-view-grounded? flight))
          (define controlled (handle-key (flight-view-aircraft flight) key))
          (define plane (if grounded? (set-roll controlled 0) controlled))]
    (make-flight-view plane (flight-view-airframe flight)
                      (flight-view-width flight) (flight-view-height flight)
                      grounded? (flight-view-map-request flight) (flight-view-map-image flight))))

(: update-flight-map (FlightView -> FlightView))
;; Request one tile at a time. A new tile or zoom replaces the previous image.
(define (update-flight-map flight)
  (local [(define plane (flight-view-aircraft flight))
          (define position (aircraft-position plane))
          (define zoom (altitude->zoom (aircraft-altitude plane)))
          (define location (position->tile-location position MAP-ORIGIN zoom))
          (define key (tile-location-key location))
          (define previous (flight-view-map-request flight))
          (define request
            (if (or (false? previous)
                    (and (promise-forced? (tile-request-download previous))
                         (not (string=? (tile-request-key previous) key))))
                (local [(define image (box #false))]
                  (make-tile-request
                   key
                   (delay/thread
                    (set-box! image (deg_coordinates->tile position MAP-ORIGIN zoom)))
                   image))
                previous))
          (define tile
            (if (string=? (tile-request-key request) key)
                (unbox (tile-request-image request))
                #false))]
    (make-flight-view plane (flight-view-airframe flight)
                      (flight-view-width flight) (flight-view-height flight)
                      (flight-view-grounded? flight) request
                      (if (false? tile)
                          map-area
                          (render-map tile (tile-location-x location) (tile-location-y location))))))

(: draw-flight (FlightView -> Image))
;; Renders the current aircraft's instruments in the fullscreen viewport.
(define (draw-flight flight)
  (render-cockpit-to-fit (flight-view-aircraft flight)
                        (flight-view-width flight) (flight-view-height flight)
                        (flight-view-map-image flight)))

(: flight-ended? (FlightView -> Boolean))
;; Detects ground contact after the aircraft has been airborne.
(define (flight-ended? flight)
  (and (not (flight-view-grounded? flight))
       (ground-reached? (flight-view-aircraft flight))))

(define PARKED-VIEW (initial-flight-view CESSNA-172 960 540))
(define ROTATION-VIEW
  (make-flight-view (make-aircraft INITIAL-POSITION 0 42 0 8 0 0 100)
                    CESSNA-172 960 540 #true #false map-area))
(check-expect (flight-ended? (advance-flight PARKED-VIEW)) #false)
(check-expect (flight-view-aircraft (control-flight PARKED-VIEW "right")) INITIAL-CONDITION)
(check-expect (aircraft-pitch (flight-view-aircraft (control-flight PARKED-VIEW "down"))) -1)
(check-expect
 (aircraft-pitch
  (flight-view-aircraft
   (foldl (lambda (key flight) (control-flight flight key))
          PARKED-VIEW
          (build-list 13 (lambda (index) "up")))))
 13)
(check-expect (flight-view-grounded? (advance-flight ROTATION-VIEW)) #false)
(check-expect (flight-ended? (make-flight-view INITIAL-CONDITION CESSNA-172 960 540 #false #false map-area))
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
            (update-flight-map next)))))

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

(: configure-fullscreen-canvas (-> Void))
;; big-bang's fullscreen callback runs in its own eventspace with one
;; frame and one canvas. Keep its editor and input handlers in a borderless canvas.
(define (configure-fullscreen-canvas)
  (local [(define frame (first (get-top-level-windows)))
          (define original (first (send frame get-children)))
          (define editor (send original get-editor))
          (define borderless
            (new (class editor-canvas%
                   (super-new)
                   (define/override (on-char event) (send original on-char event))
                   (define/override (on-event event) (send original on-event event)))
                 [parent frame]
                 [style '(no-border no-hscroll no-vscroll deleted)]
                 [horizontal-inset 0]
                 [vertical-inset 0]))]
    (begin
      (send borderless set-canvas-background (make-object color% 0 0 0))
      (send original set-editor #false)
      (send borderless set-editor editor)
      (send frame change-children (lambda (_) (list borderless)))
      (send borderless focus))))

(: start-flight (Airframe -> Aircraft))
;; Opens the fullscreen cockpit and returns the final aircraft on exit.
(define (start-flight plane-type)
  (flight-scene-aircraft
   (big-bang (initial-flight-view plane-type 960 540)
     (name (string-append "Flight simulator - " (airframe-name plane-type)))
     (display-mode 'fullscreen
                   (lambda (flight width height)
                     (begin
                       (configure-fullscreen-canvas)
                       (resize-flight flight width height))))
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
(provide configure-fullscreen-canvas)
