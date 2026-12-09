;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname launcher) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #f ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: launcher.rkt
; Date: 30.11.2026
; Author: Leonida Ilijoska, Edoardo Fiorini, Lorenzo Felix
; Purpose: Opens the fullscreen menu and starts the selected flight.
; Homemade with passion by: Leonida Ilijoska, Edoardo Fiorini, Lorenzo Felix

(require sludges)
(require 2htdp/universe)
(require 2htdp/image)
(require "model.rkt")
(require "main.rkt")
(require "launcher-menu.rkt")
(require "map-point-picker.rkt")

;; A SimulatorWorld is one of:
;; - Menu, while the player chooses a route and aircraft
;; - FlightScene, once the flight or crash sequence is running
;; The handlers use menu? to dispatch within one fullscreen window.
(define-type SimulatorWorld (mixed Menu FlightScene))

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
;; Sets the initial viewport. A crash scene already has its frozen cockpit image.
(define (resize-simulator world width height)
  (cond [(menu? world) (resize-menu world width height)]
        [(flight-view? world) (resize-flight world width height)]
        [else world]))

(: tick-simulator (SimulatorWorld -> SimulatorWorld))
;; Advances the menu, the flight physics, or the crash animation.
(define (tick-simulator world)
  (if (menu? world) (advance-menu world) (advance-flight-scene world)))

(: draw-simulator (SimulatorWorld -> Image))
;; Draws the menu, live cockpit, or crash sequence for the current world.
(define (draw-simulator world)
  (if (menu? world) (render-menu world) (draw-flight-scene world)))

(define FINAL-WORLD
  (big-bang INITIAL-MENU
    (name "Racket Fly Simulator")
    (display-mode 'fullscreen resize-simulator)
    (on-tick tick-simulator DT)
    ;; Escape goes back from a flight to the menu, and quits from the menu.
    (on-key (lambda (world key)
              (cond [(and (key=? key "escape") (menu? world)) (stop-with world)]
                    [(key=? key "escape") (back-to-menu world)]
                    [(menu? world) (choose-flight world key)]
                    [else (control-flight-scene world key)])))
    ;; Only button presses in the menu can select route points.
    (on-mouse (lambda (world x y event)
                (if (and (menu? world) (mouse=? event "button-down"))
                    (select-menu-point world x y)
                    world)))
    (to-draw draw-simulator)
    (close-on-stop #true)))

(if (menu? FINAL-WORLD) #false (flight-scene-aircraft FINAL-WORLD))
