;; Smart-Livestock-Cover :: heat-stress-trigger
;;
;; Automated payouts based on Temperature-Humidity Index (THI) thresholds.
;; No traits or cross-contract calls. THI is a scaled uint (e.g., THI*100).

(define-constant ERR-NOT-AUTHORIZED (err u401))
(define-constant ERR-PAUSED (err u409))
(define-constant ERR-DAY-EXISTS (err u4091))
(define-constant ERR-OUT-OF-BOUNDS (err u422))
(define-constant ERR-INVALID-CONFIG (err u4221))
(define-constant OK (ok true))

;; ----------------------------------------------------------------------------
;; Storage
;; ----------------------------------------------------------------------------

(define-data-var admin (optional principal) none)
(define-data-var paused bool false)

;; THI threshold (inclusive) and minimum consecutive hot days to trigger
(define-data-var thi-threshold uint u7200)   ;; 72.00 default
(define-data-var min-duration uint u3)      ;; 3 consecutive days

;; Bounds for THI to reject outliers
(define-data-var min-thi uint u0)
(define-data-var max-thi uint u10000)

;; Last trigger epoch (day)
(define-data-var last-trigger (optional uint) none)

;; Submitted THI by day
(define-map thi-by-day { day: uint }
  { thi: uint, submitter: principal, timestamp: uint })

;; Hot streak counter per day (consecutive days above threshold)
(define-map streak-by-day { day: uint } { streak: uint })

;; Trigger flag per day
(define-map triggered-by-day { day: uint } { triggered: bool })

;; ----------------------------------------------------------------------------
;; Admin
;; ----------------------------------------------------------------------------

(define-read-only (get-admin)
  (var-get admin)
)

(define-private (assert-admin)
  (match (var-get admin)
    some-admin (is-eq tx-sender some-admin)
    false
  )
)

(define-public (set-admin (new-admin principal))
  (match (var-get admin)
    some-admin (if (is-eq tx-sender some-admin)
                   (begin (var-set admin (some new-admin)) OK)
                   ERR-NOT-AUTHORIZED)
    (begin (var-set admin (some new-admin)) OK)
  )
)

(define-public (set-config (min uint) (max uint) (threshold uint) (duration uint))
  (begin
    (try! (if (<= min max) OK ERR-INVALID-CONFIG))
    (try! (if (<= min threshold) OK ERR-INVALID-CONFIG))
    (try! (if (<= threshold max) OK ERR-INVALID-CONFIG))
    (try! (if (> duration u0) OK ERR-INVALID-CONFIG))
    (try! (if (assert-admin) OK ERR-NOT-AUTHORIZED))
    (var-set min-thi min)
    (var-set max-thi max)
    (var-set thi-threshold threshold)
    (var-set min-duration duration)
    OK))

(define-public (set-paused (flag bool))
  (begin
    (try! (if (assert-admin) OK ERR-NOT-AUTHORIZED))
    (var-set paused flag)
    OK))

;; ----------------------------------------------------------------------------
;; Submissions
;; ----------------------------------------------------------------------------

(define-read-only (get-config)
  { min: (var-get min-thi)
  , max: (var-get max-thi)
  , thi-threshold: (var-get thi-threshold)
  , min-duration: (var-get min-duration)
  , paused: (var-get paused) })

(define-read-only (get-day (day uint))
  (default-to { thi: u0, submitter: tx-sender, timestamp: u0 }
    (map-get? thi-by-day { day: day }))
)

(define-read-only (get-streak (day uint))
  (default-to u0 (get streak (map-get? streak-by-day { day: day })))
)

(define-read-only (is-triggered (day uint))
  (default-to false (get triggered (map-get? triggered-by-day { day: day })))
)

(define-read-only (get-last-trigger)
  (var-get last-trigger)
)

(define-public (submit (day uint) (thi uint))
  (let (
        (min (var-get min-thi))
        (max (var-get max-thi))
        (th  (var-get thi-threshold))
        (dur (var-get min-duration))
      )
    (begin
      (try! (if (not (var-get paused)) OK ERR-PAUSED))
      (try! (if (and (<= min thi) (<= thi max)) OK ERR-OUT-OF-BOUNDS))
(match (map-get? thi-by-day { day: day })
        entry ERR-DAY-EXISTS
        (begin
          (map-set thi-by-day { day: day }
{ thi: thi, submitter: tx-sender, timestamp: day })
          (let (
                (prev-streak (if (> day u0) (get-streak (- day u1)) u0))
                (curr (if (>= thi th) (+ prev-streak u1) u0))
              )
            (begin
              (map-set streak-by-day { day: day } { streak: curr })
              (if (>= curr dur)
                  (begin
                    (map-set triggered-by-day { day: day } { triggered: true })
                    (var-set last-trigger (some day))
                    OK)
                  (begin
                    (map-set triggered-by-day { day: day } { triggered: false })
                    OK)))))))
))

;; ----------------------------------------------------------------------------
;; Read-only summary (no recursion)
;; ----------------------------------------------------------------------------

(define-read-only (get-summary (day uint))
  { reading: (get-day day)
  , streak: (get-streak day)
  , triggered: (is-triggered day)
  , last-trigger: (get-last-trigger) })

;; Private reading validator
(define-private (validate-reading (val uint))
  (let ((min (var-get min-thi)) (max (var-get max-thi)))
    (if (and (<= min val) (<= val max)) OK ERR-OUT-OF-BOUNDS)))

;; ----------------------------------------------------------------------------
;; Sanity examples
;; ----------------------------------------------------------------------------

(define-read-only (example-config)
  (get-config)
)

(define-read-only (example-empty)
  (and (is-eq (var-get paused) false)
       (is-eq (var-get min-thi) u0))
)

;; ----------------------------------------------------------------------------
;; Notes
;; - THI values use fixed-point scaling (e.g., *100).
;; - Streaks count consecutive days at/above threshold; on drop, streak resets.
;; - A trigger window opens when streak >= min-duration for that day.
;; - No external calls; admin only manages config and pause.
;; ----------------------------------------------------------------------------
