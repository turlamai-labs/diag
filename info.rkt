#lang info

(define name "diag")

;; Family diagnostics package: the automotive diagnostic protocol layers
;; (ISO 15765-2 ISO-TP, ISO 14229 UDS, and later DoIP) shared by the
;; family's ECU tools. Extracted from FlashPilot's proven implementation
;; (2026-12-21); FlashPilot migrates onto this package in its own slice.

(define version "0.1")
(define collection 'multi)
(define deps '("base"))
(define build-deps '("rackunit-lib"))
(define pkg-desc "Pure-Racket automotive diagnostics: ISO 15765-2 ISO-TP codec (classic CAN and CAN FD) and ISO 14229 UDS protocol (services, NRCs, P2/P2* client)")
(define pkg-authors '("turlamai"))
(define license 'AGPL-3.0)
