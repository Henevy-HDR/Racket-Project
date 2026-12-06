;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-intermediate-lambda-reader.ss" "lang")((modname render) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #f #t none #f ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: render.rkt
; Date: 12.11.2026
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Purpose: imports model.rkt and only contains drawing
;          functions.

(require 2htdp/image)
(require sludges)
(require "model.rkt")
(require "cockpit-instruments.rkt")
(require "cloud_animations.rkt")
(require "windshield_rain.rkt")
(require "terrain.rkt")

;; Modified state variables: none. These functions return converted values
;; or images without changing the aircraft or advancing the simulation.

;; metres-to-feet : Number -> Number
(: metres-to-feet (Number -> Number))
;; Converts physics distances to the altimeter's display unit.
(define (metres-to-feet metres)
  (* metres (/ 1250 381)))

;; mps-to-knots : Number -> Number
(: mps-to-knots (Number -> Number))
;; Converts airspeed in metres/second to knots.
(define (mps-to-knots speed)
  (* speed (/ 900 463)))

;; mps-to-feet-per-minute : Number -> Number
(: mps-to-feet-per-minute (Number -> Number))
;; Converts vertical speed while preserving its climb/descent sign.
(define (mps-to-feet-per-minute speed)
  (* 60 (metres-to-feet speed)))

(: render-map (Image -> Image))
;; Scales the tile to the cockpit's square map area.
(define (render-map tile)
  (local [(define width (image-width tile))]
    ;; bitmap/url can return a 1-pixel placeholder after a failed download.
    (if (<= width 1)
        map-area
        (scale (/ (image-width map-area) width) tile))))

(: render-cockpit (Aircraft Image -> Image))
;; Aircraft, Position, Degree and Throttle are defined and exemplified in model.rkt.
;; Draws every instrument from the same aircraft snapshot.
;; Physics retains SI units; only drawing converts to cockpit units.
(define (render-cockpit plane map-image)
  (render-cockpit-over plane map-image day-canvas))

(: render-cockpit-over (Aircraft Image Image -> Image))
(define (render-cockpit-over plane map-image background)
  (compose-cockpit-over
   background
   (render-yoke (aircraft-roll plane))
   (render-throttle (aircraft-throttle plane))
   (render-compass (aircraft-heading plane))
   (render-altimeter (metres-to-feet (aircraft-altitude plane)))
   (render-airspeed (mps-to-knots (aircraft-airspeed plane)))
   (render-vspeed (mps-to-feet-per-minute (aircraft-vspeed plane)))
   (render-horizon (aircraft-pitch plane) (aircraft-roll plane))
   map-image))

(: render-windshield (Aircraft DegreeCoordinate CloudWorld Windshield -> Image))
;; Draws the outside scene and the effects on the glass in cockpit coordinates.
(define (render-windshield plane departure clouds glass)
  (local [(define strength (windshield-strength glass))
          (define sky (if (zero? strength) day-canvas cloudy-day))
          (define outside
            (render-terrain plane departure (overlay (draw-cloud-layer clouds) sky)))]
    (overlay (draw-windshield-water glass)
             (draw-air-streaks (* 22 strength) (windshield-frame glass) outside))))

(: render-cockpit-to-fit (Aircraft Integer Integer Image -> Image))
(define (render-cockpit-to-fit plane width height map-image)
  (render-cockpit-over-to-fit plane width height map-image day-canvas))

(: render-cockpit-over-to-fit (Aircraft Integer Integer Image Image -> Image))
;; Keeps the instrument panel in proportion and fills the rest of the viewport.
(define (render-cockpit-over-to-fit plane width height map-image background)
  (local [(define cockpit (render-cockpit-over plane map-image background))
          (define size (min (/ width (image-width cockpit))
                            (/ height (image-height cockpit))))]
    (place-image (scale size cockpit) (/ width 2) (/ height 2)
                 (rectangle width height "solid" (make-color 17 21 25)))))

(define (render-scenery-credit cockpit departure)
  (if (terrain-ready? departure)
      (local [(define credit
                (text "© OpenStreetMap contributors · Elevation: Mapzen / AWS" 12 "white"))
              (define badge
                (overlay credit (rectangle (+ 14 (image-width credit)) 21 "solid"
                                           (make-color 17 21 25 230))))]
        (place-image/align badge (image-width cockpit) (image-height cockpit)
                           "right" "bottom" cockpit))
      cockpit)
      )

;; These functions are non-recursive; no termination arguments are needed.

(provide render-cockpit render-cockpit-to-fit render-cockpit-over-to-fit render-windshield
         render-scenery-credit render-map map-area metres-to-feet mps-to-knots
         mps-to-feet-per-minute)
