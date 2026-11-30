;; The first three lines of this file were inserted by DrRacket. They record metadata
;; about the language level of this file in a form that our tools can easily process.
#reader(lib "htdp-advanced-reader.ss" "lang")((modname controls) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #t ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Date: 30.11.2026
; Author: Leonida Ilioska, Edoardo Fiorini, Lorenzo Felix
; Filename: launcher.rkt
; Purpose: Acts as the main game menu launcher 
; TODO: Everything

(require "main.rkt")
(require sludges)
(require 2htdp/universe)


;;Settigs updater. 


;; this calls the main method from main, from the launcher.
(big-bang INITIAL-CONDITION
  (name "Flight simulator")
  (on-tick update-world DT) ; tiki tiki phonk
  (on-key handle-key)
  (to-draw render-cockpit)
  (stop-when ground-reached?))




