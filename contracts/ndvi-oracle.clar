;; Smart-Livestock-Cover :: ndvi-oracle
;;
;; Vegetation index feed and drought anomaly detection.
;; No cross-contract calls and no trait usage.
;; Uses scaled-integer NDVI (e.g., NDVI * 10_000) to avoid floats.

(define-constant ERR-NOT-AUTHORIZED (err u401))
(define-constant ERR-PAUSED (err u409))
(define-constant ERR-OUT-OF-BOUNDS (err u422))
(define-constant ERR-DAY-EXISTS (err u4091))
(define-constant ERR-INVALID-CONFIG (err u4221))
(define-constant OK (ok true))

;; Scaling helper for comments: NDVI in [0, 10000] ~ [0.0, 1.0]
(define-constant NDVI-SCALE u10000)

;; ----------------------------------------------------------------------------
;; Storage
;; ----------------------------------------------------------------------------

;; Admin is optional until set. First caller may set it.
(define-data-var admin (optional principal) none)

(define-data-var paused bool false)

;; Bounds and drought threshold (inclusive). All scaled as integers.
(define-data-var min-ndvi uint u0)
(define-data-var max-ndvi uint u10000)
(define-data-var drought-threshold uint u2500) ;; 0.25 default

;; Last day seen (monotonic non-decreasing if callers submit in order)
(define-data-var last-day uint u0)

;; Per-day NDVI submission
(define-map ndvi-by-day
  { day: uint }
  { ndvi: uint, submitter: principal, timestamp: uint })

;; Drought flag by day
(define-map drought-flag
  { day: uint }
  { drought: bool })

;; ----------------------------------------------------------------------------
;; Admin helpers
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

(define-public (set-config (min uint) (max uint) (threshold uint))
  (begin
    (try! (if (<= min max) OK ERR-INVALID-CONFIG))
    (try! (if (<= min threshold) OK ERR-INVALID-CONFIG))
    (try! (if (<= threshold max) OK ERR-INVALID-CONFIG))
    (try! (if (assert-admin) OK ERR-NOT-AUTHORIZED))
    (var-set min-ndvi min)
    (var-set max-ndvi max)
    (var-set drought-threshold threshold)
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
  { min: (var-get min-ndvi)
  , max: (var-get max-ndvi)
  , drought-threshold: (var-get drought-threshold)
  , paused: (var-get paused) })

(define-read-only (get-last-day)
  (var-get last-day)
)

(define-read-only (get-day (day uint))
  (default-to { ndvi: u0, submitter: tx-sender, timestamp: u0 }
    (map-get? ndvi-by-day { day: day }))
)

(define-read-only (is-drought-day (day uint))
  (default-to false (get drought (map-get? drought-flag { day: day })))
)

(define-public (submit (day uint) (ndvi uint))
  (let (
        (min (var-get min-ndvi))
        (max (var-get max-ndvi))
        (th (var-get drought-threshold))
      )
    (begin
      (try! (if (not (var-get paused)) OK ERR-PAUSED))
      (try! (if (and (<= min ndvi) (<= ndvi max)) OK ERR-OUT-OF-BOUNDS))
(match (map-get? ndvi-by-day { day: day })
        entry ERR-DAY-EXISTS
        (begin
          (map-set ndvi-by-day { day: day }
{ ndvi: ndvi, submitter: tx-sender, timestamp: day })
          (if (<= ndvi th)
              (map-set drought-flag { day: day } { drought: true })
              (map-set drought-flag { day: day } { drought: false }))
(if (> day (var-get last-day)) (begin (var-set last-day day) true) false)
          OK)))
))

;; ----------------------------------------------------------------------------
;; View helpers (no recursion; simple per-day summaries)
;; ----------------------------------------------------------------------------

(define-read-only (get-summary (day uint))
  { reading: (get-day day)
  , drought: (is-drought-day day)
  , last-day: (get-last-day)
  , config: (get-config) })

;; Private validator used by tests or tooling (returns (ok true) or error)
(define-private (validate-reading (val uint))
  (let ((min (var-get min-ndvi)) (max (var-get max-ndvi)))
    (if (and (<= min val) (<= val max)) OK ERR-OUT-OF-BOUNDS)))

;; ----------------------------------------------------------------------------
;; Tests and examples (read-only)
;; ----------------------------------------------------------------------------

(define-read-only (example-config)
  (get-config)
)

(define-read-only (example-empty)
  (and (is-eq (var-get paused) false)
       (is-eq (var-get min-ndvi) u0))
)

;; ----------------------------------------------------------------------------
;; Notes
;; - All NDVI values use NDVI-SCALE to avoid fractions.
;; - Drought classification is a simple threshold (<= drought-threshold).
;; - Callers should avoid duplicate days; contract enforces uniqueness.
;; - Admin controls only configuration and pause state.
;; - No external dependencies; safe for offline analysis.
;; ----------------------------------------------------------------------------
