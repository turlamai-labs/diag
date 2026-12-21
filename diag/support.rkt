#lang racket/base

;; Shared support surface for the diagnostic protocol layers: clock,
;; hex serialization, cooperative cancellation and the neutral error
;; hierarchy. Semantics are the ones FlashPilot's core developed in
;; production (cancel token = zero-count semaphore; hex accepts 0x
;; prefix and interior separators); the error types are package-neutral
;; so every family product can catch them without a product dependency.
;; Product-specific error surfaces stay product-side: a product wraps
;; these at ITS boundary when its wire contract demands its own types.

(require racket/format
         racket/string)

(provide now-millis
         (struct-out exn:diag)
         (struct-out exn:diag:cancelled)
         (struct-out exn:diag:validation)
         make-cancelled-error
         make-validation-error
         raise-validation
         make-cancel-token
         cancel-token!
         cancel-token-cancelled?
         cancel-evt
         hex-digit?
         hex-parse
         bytes->hex)

;; ----------------------------------------------------------------------------
;; Clock: exact milliseconds (floor), stable across the protocol layers.
;; ----------------------------------------------------------------------------

(define (now-millis)
  (inexact->exact (floor (current-inexact-milliseconds))))

;; ----------------------------------------------------------------------------
;; Neutral error hierarchy. exn:diag is the family root; cancelled and
;; validation are the two the protocol layers actually raise. A product
;; that needs its own types catches these and re-raises at its edge —
;; never the other way around.
;; ----------------------------------------------------------------------------

(struct exn:diag exn:fail () #:transparent)
(struct exn:diag:cancelled exn:diag () #:transparent)
(struct exn:diag:validation exn:diag () #:transparent)

(define (make-cancelled-error)
  (exn:diag:cancelled "Request cancelled." (current-continuation-marks)))

(define (make-validation-error message)
  (exn:diag:validation message (current-continuation-marks)))

(define (raise-validation message)
  (raise (make-validation-error message)))

;; ----------------------------------------------------------------------------
;; Cooperative cancellation: a cancel token is a zero-count semaphore.
;; Posting it fires every waiter's cancel-evt; polling stays
;; cooperative (the protocol loops sync on the event, never block).
;; ----------------------------------------------------------------------------

(struct cancel-token (sema))

(define (make-cancel-token) (cancel-token (make-semaphore 0)))

(define (cancel-token! t)
  (semaphore-post (cancel-token-sema t)))

(define (cancel-token-cancelled? t)
  (and t (sync/timeout 0 (cancel-token-sema t)) #t))

;; A synchronizable event that fires when the token is cancelled;
;; #f means "no cancellation" and answers never-evt.
(define (cancel-evt t)
  (if t
      (handle-evt (semaphore-peek-evt (cancel-token-sema t)) (lambda (_) (void)))
      never-evt))

;; ----------------------------------------------------------------------------
;; Hex serialization: hex-parse accepts a 0x prefix and interior spaces
;; or dashes, rejects odd lengths and non-hex characters (through
;; raise-validation). bytes->hex is lowercase, two digits per byte.
;; ----------------------------------------------------------------------------

(define (hex-digit? c)
  (or (char-numeric? c)
      (and (char>=? c #\a) (char<=? c #\f))
      (and (char>=? c #\A) (char<=? c #\F))))

(define (hex-value c)
  (cond
    [(char-numeric? c) (- (char->integer c) 48)]
    [(char<=? c #\F) (- (char->integer c) 55)]
    [else (- (char->integer c) 87)]))

(define (string-blank? s)
  (or (not (string? s)) (zero? (string-length (string-trim s)))))

(define (hex-parse input)
  (unless (and (string? input) (not (string-blank? input)))
    (raise-argument-error 'hex-parse "non-blank string" input))
  (define trimmed (string-trim input))
  (define no-prefix
    (if (>= (string-length trimmed) 2)
        (let ([two (substring trimmed 0 2)])
          (if (or (string=? two "0x") (string=? two "0X"))
              (substring trimmed 2)
              trimmed))
        trimmed))
  (define cleaned (string-replace (string-replace no-prefix " " "") "-" ""))
  (cond
    [(zero? (string-length cleaned)) (raise-validation "Hex payload is empty.")]
    [(odd? (string-length cleaned))
     (raise-validation
      (format "Hex payload has an odd number of digits: '~a'." input))]
    [else
     (for/list ([i (in-range 0 (string-length cleaned) 2)])
       (define a (string-ref cleaned i))
       (define b (string-ref cleaned (+ i 1)))
       (unless (and (hex-digit? a) (hex-digit? b))
         (raise-validation
          (format "Hex payload contains non-hex characters: '~a'." input)))
       (+ (* 16 (hex-value a)) (hex-value b)))]))

;; Accepts a byte list (the protocol layers' convention, FlashPilot
;; heritage) or a byte string.
(define (bytes->hex bs)
  (string-append*
   (for/list ([b (in-list (if (bytes? bs) (bytes->list bs) bs))])
     (~r b #:base 16 #:min-width 2 #:pad-string "0"))))
