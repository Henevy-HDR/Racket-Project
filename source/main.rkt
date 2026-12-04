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
(require racket/private/reqprov)
(require (only-in racket/base [define define-method]))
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
(require "cloud_animations.rkt")
(require "windshield_rain.rkt")
(require "terrain.rkt")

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

;; A FlightView stores the aircraft, airframe, viewport, route, map and windshield view.
(define-struct flight-view ([aircraft Aircraft] [airframe Airframe]
                           [width Integer] [height Integer] [grounded? Boolean]
                           [map-request (mixed Boolean TileRequest)]
                           [map-image Image]
                           [departure DegreeCoordinate] [arrival DegreeCoordinate]
                           [clouds CloudWorld] [glass Windshield]))

;; A FlightScene is a takeoff roll, airborne flight, or crash sequence.
(define-type FlightScene (mixed FlightView Crash))

;; INITIAL CONDITIONS
;; Position heading must agree with the aircraft heading.
(define INITIAL-POSITION (make-Position 0 0 0))
;; All airframes start parked at zero altitude, airspeed, and throttle.
(define INITIAL-CONDITION (make-aircraft INITIAL-POSITION 0 0 0 0 0 0 0))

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

(: ground-reached? (Aircraft -> Boolean))
;; Reports whether the aircraft is at or below flat ground level.
(define (ground-reached? plane)
  (<= (aircraft-altitude plane) 0))

;; START SIMULATOR
(: initial-route-flight-view (Airframe Integer Integer DegreeCoordinate DegreeCoordinate -> FlightView))
;; Starts the chosen airframe on the ground and selects clear or rainy weather.
(define (initial-route-flight-view plane-type width height departure arrival)
  (make-flight-view INITIAL-CONDITION plane-type width height #true #false map-area
                    departure arrival start-cloud-world
                    (set-rain-strength dry-windshield (* 2 (random 2)))))

(: resize-flight (FlightView Integer Integer -> FlightView))
;; Changes the viewport dimensions and preserves the in-flight aircraft state.
(define (resize-flight flight width height)
  (make-flight-view (flight-view-aircraft flight) (flight-view-airframe flight)
                    width height (flight-view-grounded? flight)
                    (flight-view-map-request flight) (flight-view-map-image flight)
                    (flight-view-departure flight) (flight-view-arrival flight)
                    (flight-view-clouds flight) (flight-view-glass flight)))

(: with-flight-state (FlightView Aircraft Boolean CloudWorld Windshield -> FlightView))
;; Updates the moving parts of the flight while preserving viewport, map and route.
(define (with-flight-state flight plane grounded? clouds glass)
  (make-flight-view plane (flight-view-airframe flight)
                    (flight-view-width flight) (flight-view-height flight) grounded?
                    (flight-view-map-request flight) (flight-view-map-image flight)
                    (flight-view-departure flight) (flight-view-arrival flight)
                    clouds glass))

(: advance-flight (FlightView -> FlightView))
;; Applies the ground constraint until the physics produces positive altitude.
(define (advance-flight flight)
  (local [(define plane-type (flight-view-airframe flight))
          (define plane (flight-view-aircraft flight))
          (define grounded? (flight-view-grounded? flight))
          (define next
            (if grounded? (step-ground-aircraft plane-type plane DT)
                (update-world plane-type plane)))
          (define still-grounded? (and grounded? (ground-reached? next)))
          (define clouds (flight-view-clouds flight))]
    (with-flight-state flight next still-grounded?
                       (if still-grounded? clouds (cloud-animation-tick clouds))
                       (windshield-tick (flight-view-glass flight)))))

(: control-flight (FlightView KeyEvent -> FlightView))
;; Applies flight controls. The wheels keep the wings level on the ground.
(define (control-flight flight key)
  (local [(define grounded? (flight-view-grounded? flight))
          (define controlled (handle-key (flight-view-aircraft flight) key))]
    (with-flight-state flight (if grounded? (set-roll controlled 0) controlled) grounded?
                       (flight-view-clouds flight)
                       (handle-windshield-key (flight-view-glass flight) key))))

(: update-flight-map (FlightView -> FlightView))
;; Request one tile at a time. A new tile or zoom replaces the previous image.
(define (update-flight-map flight)
  (local [(define plane (flight-view-aircraft flight))
          (define position (aircraft-position plane))
          (define departure (flight-view-departure flight))
          (define zoom (altitude->zoom (aircraft-altitude plane)))
          (define key (position->tile-url position departure zoom))
          (define previous (flight-view-map-request flight))
          (define request
            (if (or (false? previous)
                    (and (promise-forced? (tile-request-download previous))
                         (not (string=? (tile-request-key previous) key))))
                (local [(define image (box #false))]
                  (make-tile-request
                   key
                   (delay/thread
                    (set-box! image (deg_coordinates->tile position departure zoom)))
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
                          (render-map
                           (add_marker_to_map (distance->degree-coord position departure)
                                              (- (aircraft-heading plane)) zoom tile)))
                      departure (flight-view-arrival flight)
                      (flight-view-clouds flight) (flight-view-glass flight))))

(: draw-flight (FlightView -> Image))
;; Renders the current aircraft's instruments in the fullscreen viewport.
(define (draw-flight flight)
  (local [(define departure (flight-view-departure flight))
          (define plane (flight-view-aircraft flight))]
    (render-scenery-credit
     (render-cockpit-over-to-fit
      plane (flight-view-width flight) (flight-view-height flight)
      (flight-view-map-image flight)
      (render-windshield plane departure (flight-view-clouds flight) (flight-view-glass flight)))
     departure)))

(: flight-ended? (FlightView -> Boolean))
;; Detects ground contact after the aircraft has been airborne.
(define (flight-ended? flight)
  (and (not (flight-view-grounded? flight))
       (ground-reached? (flight-view-aircraft flight))))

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
            (begin
              (update-terrain! (flight-view-aircraft next) (flight-view-departure next))
              (update-flight-map next))))))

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
                   ;; The GUI calls these overrides through their external names.
                   (override [_forward-char on-char] [_forward-event on-event])
                   (define-method (_forward-char event) (send original on-char event))
                   (define-method (_forward-event event) (send original on-event event)))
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

(provide INITIAL-CONDITION DT)
(provide update-world ground-reached?)
(provide FlightView flight-view? flight-view-aircraft
         initial-route-flight-view resize-flight advance-flight control-flight
         draw-flight flight-ended?)
(provide FlightScene advance-flight-scene control-flight-scene
         draw-flight-scene flight-scene-aircraft)
(provide configure-fullscreen-canvas)
