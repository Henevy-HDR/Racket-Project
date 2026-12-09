;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname simulator) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #t ((lib "sludges.rkt" "teachpack" "htdp")) #f)))

; Filename: simulator.rkt
; Date: 9.12.2026
; Author: Leonida Ilijoska, Edoardo Fiorini, Lorenzo Felix
; Purpose: Event handlers that dispatch the fullscreen big-bang loop between the
;          launcher menu and the flight scenes. Kept apart from launcher.rkt so
;          that test.rkt can check them without opening the simulator window.

(require sludges)
(require 2htdp/universe)
(require 2htdp/image)
(require "model.rkt")
(require "main.rkt")
(require "launcher-menu.rkt")
(require "map-point-picker.rkt")

;; A SimulatorWorld is one of:
;; - Menu, while the player chooses a route and aircraft
;; - FlightScene, once the flight, crash or completion sequence is running
;; The handlers use menu? to dispatch within one fullscreen window.
(define-type SimulatorWorld (mixed Menu FlightScene))
;; Examples: INITIAL-MENU (launcher-menu.rkt) is a Menu; the result of
;; initial-route-flight-view (main.rkt) is a FlightScene.

(: choose-flight (Menu KeyEvent -> SimulatorWorld))
;; Starts the chosen flight at the menu's viewport size when a listed key is pressed.
;; Other keys go to the map browser, which handles panning and zooming.
(define (choose-flight menu key)
  (local [(define chosen (airframe-for-key key))]
    (if (airframe? chosen)
        (local [(define points (menu-points menu))]
          (initial-route-flight-view chosen (menu-width menu) (menu-height menu)
                                     (pick-points-takeoff points) (pick-points-landing points)))
        (browse-menu-map menu key))))

(: back-to-menu (FlightScene -> Menu))
;; Leaves the flight for a new launcher menu that fills the same window.
(define (back-to-menu scene)
  (local [(define frame (draw-flight-scene scene))]
    (resize-menu INITIAL-MENU (image-width frame) (image-height frame))))

(: resize-simulator (SimulatorWorld Integer Integer -> SimulatorWorld))
;; Sets the initial viewport. A crash or completion scene already has its frozen cockpit image.
(define (resize-simulator world width height)
  (cond [(menu? world) (resize-menu world width height)]
        [(flight-view? world) (resize-flight world width height)]
        [else world]))

(: tick-simulator (SimulatorWorld -> SimulatorWorld))
;; Advances the menu, the flight physics, or the crash or completion animation.
(define (tick-simulator world)
  (if (menu? world) (advance-menu world) (advance-flight-scene world)))

(: draw-simulator (SimulatorWorld -> Image))
;; Draws the menu, live cockpit, or crash or completion sequence for the current world.
(define (draw-simulator world)
  (if (menu? world) (render-menu world) (draw-flight-scene world)))

(provide SimulatorWorld choose-flight back-to-menu resize-simulator
         tick-simulator draw-simulator)
