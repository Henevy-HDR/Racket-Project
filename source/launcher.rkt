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
(require "main.rkt")
(require "launcher-menu.rkt")
;; The SimulatorWorld type and the tick, draw, resize and menu-key handlers
;; live in simulator.rkt so that test.rkt can check them without opening
;; this fullscreen window.
(require "simulator.rkt")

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
