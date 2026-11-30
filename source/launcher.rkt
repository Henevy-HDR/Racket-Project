;; The first three lines of this file record DrRacket's language level.
;; Run this file in DrRacket to choose an aircraft and start a flight.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname launcher) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #t ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix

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
(define (choose-flight menu key)
  (local [(define chosen (airframe-for-key key))]
    (if (airframe? chosen)
        (initial-flight-view chosen (menu-width menu) (menu-height menu))
        menu)))

(: resize-simulator (SimulatorWorld Integer Integer -> SimulatorWorld))
(define (resize-simulator world width height)
  (if (flight-view? world)
      (resize-flight world width height)
      (resize-menu world width height)))

(: tick-simulator (SimulatorWorld -> SimulatorWorld))
(define (tick-simulator world)
  (if (flight-view? world)
      (advance-flight world)
      (advance-menu world)))

(: draw-simulator (SimulatorWorld -> Image))
(define (draw-simulator world)
  (if (flight-view? world)
      (draw-flight world)
      (render-menu world)))

(: simulator-ended? (SimulatorWorld -> Boolean))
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
