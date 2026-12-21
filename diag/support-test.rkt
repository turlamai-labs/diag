#lang racket/base

;; Support-surface tests: the neutral error hierarchy, cooperative
;; cancellation semantics (post fires every waiter; #f means never) and
;; the hex parser's accepted shapes and refusals.

(module+ test
  (require diag/support
           racket/list
           rackunit)

  (test-case "exn hierarchy: diag types are exn:fail and exn:diag"
    (check-true (exn:diag? (make-validation-error "no")))
    (check-true (exn:diag:cancelled? (make-cancelled-error)))
    (check-true (exn:fail? (make-cancelled-error)))
    (check-exn exn:diag:validation?
               (lambda () (raise-validation "bad input"))))

  (test-case "cancel token: post fires the event; unposted does not"
    (define t (make-cancel-token))
    (check-false (cancel-token-cancelled? t))
    (check-false (sync/timeout 0 (cancel-evt t)))
    (cancel-token! t)
    ;; the event's sync result is (void); truthiness is the contract.
    ;; (Checked FIRST: cancelled? consumes the post.)
    (check-true (if (sync/timeout 0 (cancel-evt t)) #t #f))
    (check-true (cancel-token-cancelled? t)))

  (test-case "no token (#f) never fires"
    (check-false (sync/timeout 0 (cancel-evt #f))))

  (test-case "hex-parse: plain, 0x prefix, interior separators"
    (check-equal? (hex-parse "AB CD") '(#xAB #xCD))
    (check-equal? (hex-parse "0xdead") '(#xDE #xAD))
    (check-equal? (hex-parse "11-22") '(#x11 #x22))
    ;; a blank string is an argument error (not a payload complaint)
    (check-exn exn:fail:contract? (lambda () (hex-parse ""))))

  (test-case "hex-parse refusals are validation errors"
    (check-exn exn:diag:validation? (lambda () (hex-parse "ABC")))
    (check-exn exn:diag:validation? (lambda () (hex-parse "ZZ")))
    (check-exn exn:fail? (lambda () (hex-parse 42))))

  (test-case "bytes->hex: list or byte string, lowercase padded"
    (check-equal? (bytes->hex '(#x0A #xFF)) "0aff")
    (check-equal? (bytes->hex (bytes #x1 #x2)) "0102"))

  (test-case "now-millis is an exact integer that advances"
    (define a (now-millis))
    (check-true (exact-integer? a))
    (check-true (<= a (now-millis)))))
