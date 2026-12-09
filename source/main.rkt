;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname main) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #f ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: main.rkt
; Date: 23.11.2026
; Author: Leonida Ilijoska, Edoardo Fiorini, Lorenzo Felix
; Purpose: Coordinates flight physics, cockpit controls, and touchdown scenes.

(require sludges)
(require racket/promise)

(require "model.rkt")
(require "physics.rkt")
(require "render.rkt")
(require "controls.rkt")
(require "crash.rkt")
(require "crash-audio.rkt")
(require "completion.rkt")
(require "mapping.rkt")
(require "cloud-animations.rkt")
(require "windshield-rain.rkt")
(require "terrain.rkt")

;; A TileRequest stores the tile URL, the download promise, and a result box.
;; The box starts at #false and receives the tile image from the worker.
(define-struct tile-request ([key String] [download (predicate promise?)] [image (predicate box?)]))

;; A FlightView stores the aircraft, airframe, viewport, route, map and windshield.
;; grounded? is #true while parked or rolling. map-request is #false until the first request.
(define-struct flight-view ([aircraft Aircraft] [airframe Airframe]
                           [width Integer] [height Integer] [grounded? Boolean]
                           [map-request (mixed Boolean TileRequest)]
                           [map-image Image]
                           [departure DegreeCoordinate] [arrival DegreeCoordinate]
                           [clouds CloudWorld] [glass Windshield]))

;; A FlightScene is one of:
;; - FlightView, on the ground or in the air
;; - Crash, after an unsafe touchdown
;; - Completion, after a successful touchdown
(define-type FlightScene (mixed FlightView Crash Completion))

;; INITIAL CONDITIONS
;; Position heading must agree with the aircraft heading.
(define INITIAL-POSITION (make-Position 0 0 0))
;; All airframes start parked at zero altitude, airspeed, and throttle.
(define INITIAL-CONDITION (make-aircraft INITIAL-POSITION 0 0 0 0 0 0 0))

;; DT : Number
;; Advances 1/30 second of simulated flight per tick, requesting 30 ticks/second.
(define DT (/ 1 30))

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

(: signed-angle (Number -> Number))
;; Controls allow full rotations. Express the attitude in [-180, 180).
(define (signed-angle angle)
  (- angle (* 360 (floor (/ (+ angle 180) 360)))))

(: safe-touchdown? (Aircraft -> Boolean))
;; A safe landing needs a gentle descent and an approximately level attitude.
(define (safe-touchdown? plane)
  (and (<= -5 (aircraft-vspeed plane) 0)
       (<= -10 (signed-angle (aircraft-pitch plane)) 15)
       (<= (abs (signed-angle (aircraft-roll plane))) 15)))

(: advance-flight (FlightView -> FlightView))
;; Advances flight physics and handles successful landings.
(define (advance-flight flight)
  (local [(define plane (flight-view-aircraft flight))
          (define type (flight-view-airframe flight))
          (define grounded? (flight-view-grounded? flight))

          ;; Select ground or airborne physics.
          (define next
            (if grounded?
                (step-ground-aircraft type plane DT)
                (step-aircraft type plane DT)))

          ;; Check whether the aircraft has landed safely.
          (define landed?
            (and (not grounded?)
                 (ground-reached? next)
                 (safe-touchdown? next)))

          ;; Determine whether the aircraft is on the ground.
          (define on-ground?
            (and (ground-reached? next)
                 (or grounded? landed?)))]

    (with-flight-state
     flight
     (if landed?
         (constrain-to-ground
          (set-pitch (set-roll next 0) 0))
         next)
     on-ground?
     (if on-ground?
         (flight-view-clouds flight)
         (cloud-animation-tick (flight-view-clouds flight)))
     (windshield-tick (flight-view-glass flight)))))

(: control-flight (FlightView KeyEvent -> FlightView))
;; Applies the aircraft and wiper controls. Bank stays at zero on the ground.
(define (control-flight flight key)
  (local [(define grounded? (flight-view-grounded? flight))
          (define controlled (handle-key (flight-view-aircraft flight) key))]
    (with-flight-state flight (if grounded? (set-roll controlled 0) controlled) grounded?
                       (flight-view-clouds flight)
                       (handle-windshield-key (flight-view-glass flight) key))))

(: update-flight-map (FlightView -> FlightView))
;; Requests one tile at a time. The cockpit shows a placeholder while the
;; current tile loads, then places the aircraft marker using its latest position.
;; Modified state: a background worker sets the new request's image box after
;; a successful download; no existing aircraft or FlightView is mutated.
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
                    (set-box! image (deg-coordinates->tile position departure zoom)))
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
                           (add-marker-to-map (distance->degree-coord position departure)
                                              (- (aircraft-heading plane)) zoom tile)))
                      departure (flight-view-arrival flight)
                      (flight-view-clouds flight) (flight-view-glass flight))))

(: draw-flight (FlightView -> Image))
;; Draws the windshield, map and aircraft instruments in the current viewport.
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
;; Detects ground contact that did not transition to a ground roll.
(define (flight-ended? flight)
  (and (not (flight-view-grounded? flight))
       (ground-reached? (flight-view-aircraft flight))))

(define ARRIVAL-RADIUS 500) ; metres from the selected arrival point

(: at-destination? (FlightView -> Boolean))
;; Aircraft positions are local metres from departure; convert to longitude
;; and latitude before comparing them with the geographic destination.
(define (at-destination? flight)
  (has-aircraft-arrived?
   (distance->degree-coord (aircraft-position (flight-view-aircraft flight))
                           (flight-view-departure flight))
   (flight-view-arrival flight) ARRIVAL-RADIUS))

(: completed-landing? (FlightView FlightView -> Boolean))
;; Only the transition from air to a safe ground roll can complete the route.
;; Passing overhead or parking within the radius cannot trigger completion.
(define (completed-landing? previous next)
  (and (not (flight-view-grounded? previous))
       (flight-view-grounded? next)
       (at-destination? next)))

(: advance-flight-scene (FlightScene -> FlightScene))
;; Advances flight or one of the touchdown animations. Sound starts only when
;; an airborne flight first changes to a crash or completion scene.
(define (advance-flight-scene scene)
  (cond
    [(crash? scene) (advance-crash scene (current-milliseconds))]
    [(completion? scene) (advance-completion scene (current-milliseconds))]
    [else
     (local [(define next (advance-flight scene))]
       (cond [(flight-ended? next)
              (local [(define impact (make-crash (flight-view-aircraft next) (draw-flight scene)
                                                  (current-milliseconds) 0))]
                (begin (play-crash-sound) impact))]
             [(completed-landing? scene next)
              (start-completion (flight-view-aircraft next) (draw-flight next))]
             [else (begin
               (update-terrain! (flight-view-aircraft next) (flight-view-departure next))
               (update-flight-map next))]))]))

(: control-flight-scene (FlightScene KeyEvent -> FlightScene))
;; Applies flight controls only to a live flight.
(define (control-flight-scene scene key)
  (if (flight-view? scene) (control-flight scene key) scene))

(: draw-flight-scene (FlightScene -> Image))
;; Draws the live cockpit, crash, or landing celebration.
(define (draw-flight-scene scene)
  (cond [(crash? scene) (draw-crash scene)]
        [(completion? scene) (draw-completion scene)]
        [else (draw-flight scene)]))

(: flight-scene-aircraft (FlightScene -> Aircraft))
;; Returns the live aircraft or its final state at ground contact.
(define (flight-scene-aircraft scene)
  (cond [(crash? scene) (crash-aircraft scene)]
        [(completion? scene) (completion-aircraft scene)]
        [else (flight-view-aircraft scene)]))

(provide INITIAL-CONDITION DT)
(provide update-world ground-reached?)
(provide FlightView flight-view? flight-view-aircraft
         initial-route-flight-view resize-flight advance-flight control-flight
         draw-flight flight-ended?)
(provide FlightScene advance-flight-scene control-flight-scene
         draw-flight-scene flight-scene-aircraft)
