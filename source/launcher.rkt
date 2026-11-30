;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname controls) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #t ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Date: 30.11.2026
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Filename: launcher.rkt
; Purpose: Acts as the main game menu launcher. Shows a menu where the
;          player picks the type of plane, then starts the flight with it.
;          Run THIS file to play.

(require sludges)
(require 2htdp/universe)
(require 2htdp/image)
(require "model.rkt")
(require "main.rkt")

;; DATA DEFINITIONS
;; An Airframe (a type of plane) is declared in model.rkt.
;; The menu's world is a (Maybe Airframe): #false while the player has not
;; chosen yet, or the chosen Airframe. The menu stops as soon as a plane is
;; chosen, and big-bang returns that final world to the launcher.
;; Modified state variables: none.

;; MENU-PLANES : (ListOf Airframe)
;; The planes offered in the menu, in order: key "1" picks the first, etc.
;; To offer a new plane, define it in model.rkt and add it here.
(define MENU-PLANES
  (list B2-SPIRIT BOEING-737 SPITFIRE CESSNA-172 QUICKSILVER-MX PIPER-CUB SR-71 X-2))

;; MENU LAYOUT

;; TODO MAKE WINDOWS EQUAL TO MAIN GAME
;; FIELD RESEARCH ON RACKET WINDOWS OPENING
;; LOGO RACKET WITH AIRPLANE (AS IMAGE)
(define MENU-WIDTH 1200)
(define MENU-HEIGHT 900)
(define MENU-BACKGROUND (rectangle MENU-WIDTH MENU-HEIGHT "solid" "midnightblue"))
(define TEXT-COLOR "white")
(define TITLE-SIZE 32)
(define OPTION-SIZE 20)
(define HINT-SIZE 16)
(define LINE-GAP (rectangle 1 20 "solid" "transparent"))


;; MENU LOGIC

(: plane-for-number ((ListOf Airframe) Integer -> (Maybe Airframe)))
;; Returns the n-th plane of the list, counting from 1,
;; or #false if there is no such plane.
(define (plane-for-number planes n)
  (cond [(empty? planes) #false]
        [(= n 1) (first planes)]
        [else (plane-for-number (rest planes) (sub1 n))]))

(check-expect (plane-for-number MENU-PLANES 1) B2-SPIRIT)
(check-expect (plane-for-number MENU-PLANES 7) SR-71)
(check-expect (plane-for-number MENU-PLANES 0) #false)
(check-expect (plane-for-number MENU-PLANES 9) #false)
(check-expect (plane-for-number '() 1) #false)

(: handle-menu-key ((Maybe Airframe) KeyEvent -> (Maybe Airframe)))
;; Picks the plane whose menu number was pressed;
;; any other key keeps the current choice.
(define (handle-menu-key choice key)
  (local [(define n (string->number key))
          (define picked (if (number? n)
                             (plane-for-number MENU-PLANES n)
                             #false))]
    (if (airframe? picked) picked choice)))

(check-expect (handle-menu-key #false "1") B2-SPIRIT)
(check-expect (handle-menu-key #false "3") SPITFIRE)
(check-expect (handle-menu-key #false "8") X-2)
(check-expect (handle-menu-key #false "9") #false)
(check-expect (handle-menu-key #false "x") #false)
(check-expect (handle-menu-key #false "left") #false)


;; MENU DRAWING

(: option-label (Integer Airframe -> String))
;; Writes the menu line for a plane: its key number, name and cruise speed.
(define (option-label n plane-type)
  (string-append (number->string n) " - " (airframe-name plane-type)
                 "  (cruise " (number->string (airframe-cruise-speed plane-type))
                 " m/s)"))

(check-expect (option-label 1 B2-SPIRIT) "1 - Northrop B-2 Spirit  (cruise 200 m/s)")
(check-expect (option-label 4 CESSNA-172) "4 - Cessna 172 Skyhawk  (cruise 60 m/s)")

(: render-options ((ListOf Airframe) Integer -> Image))
;; Stacks one menu line per plane, numbering them from n.
(define (render-options planes n)
  (cond [(empty? planes) empty-image]
        [else (above (text (option-label n (first planes)) OPTION-SIZE TEXT-COLOR)
                     (render-options (rest planes) (add1 n)))]))

(check-expect (render-options '() 1) empty-image)
(check-expect (render-options (list BOEING-737) 1)
              (above (text (option-label 1 BOEING-737) OPTION-SIZE TEXT-COLOR)
                     empty-image))

(: menu-hint ((Maybe Airframe) -> String))
;; Tells the player what to do, or which plane is starting.
(define (menu-hint choice)
  (if (airframe? choice)
      (string-append "Starting " (airframe-name choice) "...")
      "Press the number of a plane to take off"))

(check-expect (menu-hint #false) "Press the number of a plane to take off")
(check-expect (menu-hint SR-71) "Starting Lockheed SR-71 Blackbird...")

(: render-menu ((Maybe Airframe) -> Image))
;; Draws the plane selection menu.
(define (render-menu choice)
  (overlay (above (text "Choose your aircraft" TITLE-SIZE TEXT-COLOR)
                  LINE-GAP
                  (render-options MENU-PLANES 1)
                  LINE-GAP
                  (text (menu-hint choice) HINT-SIZE TEXT-COLOR))
           MENU-BACKGROUND))

(check-expect (image-width (render-menu #false)) MENU-WIDTH)
(check-expect (image-height (render-menu BOEING-737)) MENU-HEIGHT)


;; LAUNCH

(: launch ((Maybe Airframe) -> (Maybe Aircraft)))
;; Starts the flight with the chosen plane. Returns #false without flying
;; if the menu window was closed before a plane was chosen.
(define (launch choice)
  (if (airframe? choice)
      (start-flight choice)
      #false))

(check-expect (launch #false) #false)

;; Runs the menu first; big-bang returns the chosen plane when the menu
;; stops, and launch then calls the main simulator from main.rkt with it.
(launch (big-bang #false
          (name "Flight simulator - choose your aircraft")
          (on-key handle-menu-key)
          (to-draw render-menu)
          (stop-when airframe? render-menu)))
