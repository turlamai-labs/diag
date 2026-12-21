#lang racket/base

;; CAN FD codec tests: frame forms at FD data lengths — the single-frame
;; escape, the first-frame escape for lengths over 4095, and consecutive
;; chunking at dlen-1. Ported from FlashPilot's fd-test (the endpoint
;; and flash-workflow cases stay there with the modules they exercise).

(module+ test
  (require diag/isotp/codec
           racket/list
           rackunit)

  (define (byte-list n) (for/list ([i (in-range n)]) (modulo (* i 7) 256)))

  (test-case "can-fd-next-dlen snaps to legal FD lengths"
    (check-equal? (can-fd-next-dlen 8) 8)
    (check-equal? (can-fd-next-dlen 9) 12)
    (check-equal? (can-fd-next-dlen 33) 48)
    (check-equal? (can-fd-next-dlen 64) 64)
    (check-exn exn:fail? (lambda () (can-fd-next-dlen 65))))

  (test-case "FD single frame: short, escaped, and over-limit"
    ;; 1..7 short form, identical to classic
    (check-equal? (encode-single '(#x11 #x22) 64)
                  (append '(#x02 #x11 #x22) (make-list 61 0)))
    ;; 8..62: the standard FD escape [0x00][DL]
    (define payload (byte-list 10))
    (define frame (encode-single payload 64))
    (check-equal? (list-ref frame 0) #x00)
    (check-equal? (list-ref frame 1) 10)
    (check-equal? (take (drop frame 2) 10) payload)
    (check-equal? (length frame) 64)
    (check-exn exn:fail? (lambda () (encode-single (byte-list 63) 64))))

  (test-case "FD decode accepts the escaped single frame"
    (define payload (byte-list 10))
    (define frame (encode-single payload 64))
    (define decoded (try-decode-frame frame #:fd? #t))
    (check-true (isotp-frame? decoded))
    (check-equal? (isotp-frame-type decoded) 'single)
    (check-equal? (isotp-frame-payload decoded) payload)
    ;; classic decoder must not be offered FD frames (12-bit escape form)
    (check-false (try-decode-frame frame)))

  (test-case "FD first frame carries dlen-2 bytes, escape carries dlen-6"
    (define small (byte-list 100))
    (define ff (encode-first-prefix small 64))
    (check-equal? (length ff) 64)
    (check-equal? (list-ref ff 0) #x10)
    ;; payload length 100 in the PCI low byte, 62 data bytes follow
    (check-equal? (take (drop ff 2) 62) (take small 62))
    (define big (byte-list 5000))
    (define ffx (encode-first-prefix big 64))
    (check-equal? (list-ref ffx 0) #x10)
    (check-equal? (list-ref ffx 1) #x00)
    (check-equal? (take (drop ffx 6) 58) (take big 58)))

  (test-case "FD consecutive frames chunk at dlen-1"
    (define chunk (byte-list 70))
    (define cf (encode-consecutive 1 chunk 64))
    (check-equal? (length cf) 64)
    (check-equal? (list-ref cf 0) #x21)
    (check-equal? (length (drop cf 1)) 63)))
