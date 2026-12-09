#reader(lib "htdp-advanced-reader.ss" "lang")((modname crash-audio) (read-case-sensitive #t) (teachpacks ((lib "sludges.rkt" "teachpack" "htdp"))) (htdp-settings #(#t constructor repeating-decimal #t #t none #t ((lib "sludges.rkt" "teachpack" "htdp")) #f)))
; Filename: crash-audio.rkt
; Date: 30.11.2026
; Author: Leonida Ilijoska, Edoardo Fiorini, Lorenzo Felix
; Purpose: Starts asynchronous playback of the bundled crash sound.

(require sludges)
(require racket/gui/base)
(require racket/runtime-path)

(define-runtime-path CRASH-SOUND "../resources/audio/kaboom.mp3")

(: play-crash-sound (-> Boolean))
;; Starts the bundled crash sound asynchronously and reports whether it started.
;; Effect: starts external audio playback; no project state variable is changed.
(define (play-crash-sound)
  (play-sound CRASH-SOUND #true))

(provide play-crash-sound)