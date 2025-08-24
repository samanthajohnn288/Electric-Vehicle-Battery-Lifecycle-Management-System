;; Electric Vehicle Battery Registry Contract
;; Manages core battery registration, ownership, and basic information

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-BATTERY-NOT-FOUND (err u101))
(define-constant ERR-BATTERY-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-INPUT (err u103))
(define-constant ERR-NOT-OWNER (err u104))
(define-constant ERR-INVALID-STATUS (err u105))

;; Data Variables
(define-data-var next-battery-id uint u1)

;; Data Maps
(define-map batteries
  { battery-id: uint }
  {
    manufacturer: principal,
    owner: principal,
    model: (string-ascii 50),
    manufacturing-date: uint,
    initial-capacity: uint,
    current-status: (string-ascii 20),
    registration-date: uint
  }
)

(define-map battery-ownership-history
  { battery-id: uint, transfer-id: uint }
  {
    previous-owner: principal,
    new-owner: principal,
    transfer-date: uint,
    transfer-reason: (string-ascii 100)
  }
)

(define-map owner-battery-count
  { owner: principal }
  { count: uint }
)

;; Private Functions
(define-private (is-valid-status (status (string-ascii 20)))
  (or
    (is-eq status "active")
    (is-eq status "maintenance")
    (is-eq status "retired")
    (is-eq status "recycled")
    (is-eq status "recalled")
  )
)

(define-private (increment-owner-count (owner principal))
  (let ((current-count (default-to u0 (get count (map-get? owner-battery-count { owner: owner })))))
    (map-set owner-battery-count
      { owner: owner }
      { count: (+ current-count u1) }
    )
  )
)

(define-private (decrement-owner-count (owner principal))
  (let ((current-count (default-to u0 (get count (map-get? owner-battery-count { owner: owner })))))
    (if (> current-count u0)
      (map-set owner-battery-count
        { owner: owner }
        { count: (- current-count u1) }
      )
      true
    )
  )
)

;; Public Functions

;; Register a new battery
(define-public (register-battery
  (manufacturer principal)
  (model (string-ascii 50))
  (initial-capacity uint)
  (status (string-ascii 20))
)
  (let ((battery-id (var-get next-battery-id)))
    (asserts! (is-valid-status status) ERR-INVALID-STATUS)
    (asserts! (> initial-capacity u0) ERR-INVALID-INPUT)
    (asserts! (> (len model) u0) ERR-INVALID-INPUT)

    (asserts! (is-none (map-get? batteries { battery-id: battery-id })) ERR-BATTERY-ALREADY-EXISTS)

    (map-set batteries
      { battery-id: battery-id }
      {
        manufacturer: manufacturer,
        owner: tx-sender,
        model: model,
        manufacturing-date: block-height,
        initial-capacity: initial-capacity,
        current-status: status,
        registration-date: block-height
      }
    )

    (increment-owner-count tx-sender)
    (var-set next-battery-id (+ battery-id u1))

    (ok battery-id)
  )
)

;; Transfer battery ownership
(define-public (transfer-ownership
  (battery-id uint)
  (new-owner principal)
  (reason (string-ascii 100))
)
  (let ((battery-data (unwrap! (map-get? batteries { battery-id: battery-id }) ERR-BATTERY-NOT-FOUND)))
    (asserts! (is-eq (get owner battery-data) tx-sender) ERR-NOT-OWNER)
    (asserts! (not (is-eq tx-sender new-owner)) ERR-INVALID-INPUT)

    ;; Update battery ownership
    (map-set batteries
      { battery-id: battery-id }
      (merge battery-data { owner: new-owner })
    )

    ;; Record ownership history
    (map-set battery-ownership-history
      { battery-id: battery-id, transfer-id: block-height }
      {
        previous-owner: tx-sender,
        new-owner: new-owner,
        transfer-date: block-height,
        transfer-reason: reason
      }
    )

    ;; Update owner counts
    (decrement-owner-count tx-sender)
    (increment-owner-count new-owner)

    (ok true)
  )
)

;; Update battery status
(define-public (update-status
  (battery-id uint)
  (new-status (string-ascii 20))
)
  (let ((battery-data (unwrap! (map-get? batteries { battery-id: battery-id }) ERR-BATTERY-NOT-FOUND)))
    (asserts! (is-eq (get owner battery-data) tx-sender) ERR-NOT-OWNER)
    (asserts! (is-valid-status new-status) ERR-INVALID-STATUS)

    (map-set batteries
      { battery-id: battery-id }
      (merge battery-data { current-status: new-status })
    )

    (ok true)
  )
)

;; Manufacturer can update battery information
(define-public (manufacturer-update
  (battery-id uint)
  (new-model (string-ascii 50))
  (new-capacity uint)
)
  (let ((battery-data (unwrap! (map-get? batteries { battery-id: battery-id }) ERR-BATTERY-NOT-FOUND)))
    (asserts! (is-eq (get manufacturer battery-data) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> new-capacity u0) ERR-INVALID-INPUT)
    (asserts! (> (len new-model) u0) ERR-INVALID-INPUT)

    (map-set batteries
      { battery-id: battery-id }
      (merge battery-data {
        model: new-model,
        initial-capacity: new-capacity
      })
    )

    (ok true)
  )
)

;; Read-only Functions

;; Get battery information
(define-read-only (get-battery (battery-id uint))
  (map-get? batteries { battery-id: battery-id })
)

;; Get battery owner
(define-read-only (get-battery-owner (battery-id uint))
  (match (map-get? batteries { battery-id: battery-id })
    battery-data (some (get owner battery-data))
    none
  )
)

;; Get battery status
(define-read-only (get-battery-status (battery-id uint))
  (match (map-get? batteries { battery-id: battery-id })
    battery-data (some (get current-status battery-data))
    none
  )
)

;; Get owner's battery count
(define-read-only (get-owner-battery-count (owner principal))
  (default-to u0 (get count (map-get? owner-battery-count { owner: owner })))
)

;; Get ownership history
(define-read-only (get-ownership-history (battery-id uint) (transfer-id uint))
  (map-get? battery-ownership-history { battery-id: battery-id, transfer-id: transfer-id })
)

;; Check if battery exists
(define-read-only (battery-exists (battery-id uint))
  (is-some (map-get? batteries { battery-id: battery-id }))
)

;; Get next available battery ID
(define-read-only (get-next-battery-id)
  (var-get next-battery-id)
)

;; Get batteries by manufacturer
(define-read-only (is-manufacturer (battery-id uint) (manufacturer principal))
  (match (map-get? batteries { battery-id: battery-id })
    battery-data (is-eq (get manufacturer battery-data) manufacturer)
    false
  )
)

;; Verify ownership
(define-read-only (is-battery-owner (battery-id uint) (owner principal))
  (match (map-get? batteries { battery-id: battery-id })
    battery-data (is-eq (get owner battery-data) owner)
    false
  )
)

;; Get battery age in blocks
(define-read-only (get-battery-age (battery-id uint))
  (match (map-get? batteries { battery-id: battery-id })
    battery-data (some (- block-height (get manufacturing-date battery-data)))
    none
  )
)
