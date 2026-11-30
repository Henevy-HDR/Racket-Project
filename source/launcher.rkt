;; The first three lines of this file record DrRacket's language level.
;; Run this file in DrRacket to choose an aircraft and start a flight.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname launcher) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #t ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Homemade with passion by: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
;; TODO ADD MAP COORDINATES FOR EDO. 

(require sludges)
(require 2htdp/universe)
(require 2htdp/image)
(require "model.rkt")
(require "main.rkt")
(require "launcher-menu.rkt")

;; An aircraft selection changes the world from Menu to FlightView inside
;; one window, so there is no second native fullscreen transition.
(define-type SimulatorWorld (mixed Menu FlightView))

(: choose-flight (Menu KeyEvent -> SimulatorWorld))
;; Starts the chosen flight at the menu's viewport size when a listed key is pressed.
(define (choose-flight menu key)
  (local [(define chosen (airframe-for-key key))]
    (if (airframe? chosen)
        (initial-flight-view chosen (menu-width menu) (menu-height menu))
        menu)))

(: resize-simulator (SimulatorWorld Integer Integer -> SimulatorWorld))
;; Sets the viewport for whichever scene the simulator is displaying.
(define (resize-simulator world width height)
  (if (flight-view? world)
      (resize-flight world width height)
      (resize-menu world width height)))

(: tick-simulator (SimulatorWorld -> SimulatorWorld))
;; Advances the menu animation or runs one flight physics step.
(define (tick-simulator world)
  (if (flight-view? world)
      (advance-flight world)
      (advance-menu world)))

(: draw-simulator (SimulatorWorld -> Image))
;; Draws the menu or cockpit for the current world.
(define (draw-simulator world)
  (if (flight-view? world)
      (draw-flight world)
      (render-menu world)))

(: simulator-ended? (SimulatorWorld -> Boolean))
;; Signals that an active flight has reached ground level.
(define (simulator-ended? world)
  (and (flight-view? world) (flight-ended? world)))

(define FINAL-WORLD
  (big-bang INITIAL-MENU
    (name "Racket Fly Simulator")
    (display-mode 'fullscreen resize-simulator)
    (on-tick tick-simulator DT)
    (on-key (lambda (world key)
              (cond [(key=? key "escape") (stop-with world)]
                    [(flight-view? world) (control-flight world key)]
                    [else (choose-flight world key)])))
    (to-draw draw-simulator)
    (stop-when simulator-ended?)
    (close-on-stop #true)))

(if (flight-view? FINAL-WORLD) (flight-view-aircraft FINAL-WORLD) #false)
