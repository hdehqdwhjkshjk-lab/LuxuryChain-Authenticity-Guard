;; title: authenticity-verification-portal
;; version: 1.0.0
;; summary: NFC/blockchain verification portal for luxury item authenticity
;; description: This contract provides verification capabilities for customers and retailers

;; constants
(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-VERIFICATION-NOT-FOUND (err u201))
(define-constant ERR-INVALID-ITEM (err u202))
(define-constant ERR-VERIFICATION-FAILED (err u203))
(define-constant CONTRACT-OWNER tx-sender)

;; data vars
(define-data-var verification-counter uint u0)
(define-data-var total-verifications uint u0)
(define-data-var successful-verifications uint u0)

;; data maps
;; Map to store verification records
(define-map verification-records
  { verification-id: uint }
  {
    item-id: uint,
    verifier: principal,
    verification-date: uint,
    verification-method: (string-ascii 50),
    result: bool,
    verifier-location: (optional (string-ascii 100)),
    device-info: (optional (string-ascii 200)),
    verification-score: uint
  }
)

;; Map to track verification history by item
(define-map item-verifications 
  { item-id: uint, verification-index: uint }
  { verification-id: uint }
)

;; Map to track verification counts per item
(define-map item-verification-counts { item-id: uint } { count: uint })

;; Map for trusted verifiers (retailers, investigators)
(define-map trusted-verifiers 
  { verifier: principal } 
  { 
    verifier-type: (string-ascii 50),
    is-active: bool,
    verification-score: uint,
    total-verifications: uint
  }
)

;; Map to store NFC tag associations
(define-map nfc-tags 
  { nfc-tag-id: (string-ascii 100) }
  { 
    item-id: uint,
    is-active: bool,
    creation-date: uint,
    last-scanned: uint
  }
)

;; private functions
(define-private (increment-verification-counter)
  (let ((current-count (var-get verification-counter)))
    (var-set verification-counter (+ current-count u1))
    (+ current-count u1)
  )
)

(define-private (get-item-verification-count (item-id uint))
  (match (map-get? item-verification-counts { item-id: item-id })
    count-info (get count count-info)
    u0
  )
)

(define-private (increment-item-verification-count (item-id uint))
  (let ((current-count (get-item-verification-count item-id)))
    (map-set item-verification-counts 
      { item-id: item-id } 
      { count: (+ current-count u1) }
    )
    (+ current-count u1)
  )
)

(define-private (calculate-verification-score (method (string-ascii 50)) (verifier principal))
  (let (
    (base-score (if (is-eq method "NFC") u90 u70))
    (verifier-bonus (match (map-get? trusted-verifiers { verifier: verifier })
      verifier-info (if (get is-active verifier-info) u10 u0)
      u0
    ))
  )
    (+ base-score verifier-bonus)
  )
)

(define-private (update-verifier-stats (verifier principal) (success bool))
  (match (map-get? trusted-verifiers { verifier: verifier })
    verifier-info
      (begin
        (map-set trusted-verifiers
          { verifier: verifier }
          (merge verifier-info 
            { 
              total-verifications: (+ (get total-verifications verifier-info) u1),
              verification-score: (if success 
                (if (< (get verification-score verifier-info) u100) 
                  (+ (get verification-score verifier-info) u1) 
                  u100)
                (if (> (get verification-score verifier-info) u0) 
                  (- (get verification-score verifier-info) u1) 
                  u0)
              )
            }
          )
        )
        (ok true)
      )
    (ok true)
  )
)

;; public functions
;; Register a trusted verifier (retailers, investigators)
(define-public (register-trusted-verifier 
  (verifier principal) 
  (verifier-type (string-ascii 50))
  )
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set trusted-verifiers
      { verifier: verifier }
      {
        verifier-type: verifier-type,
        is-active: true,
        verification-score: u75,
        total-verifications: u0
      }
    )
    (ok true)
  )
)

;; Deactivate a trusted verifier
(define-public (deactivate-trusted-verifier (verifier principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (match (map-get? trusted-verifiers { verifier: verifier })
      verifier-info
        (begin
          (map-set trusted-verifiers
            { verifier: verifier }
            (merge verifier-info { is-active: false })
          )
          (ok true)
        )
      ERR-VERIFICATION-NOT-FOUND
    )
  )
)

;; Associate NFC tag with item
(define-public (register-nfc-tag (nfc-tag-id (string-ascii 100)) (item-id uint))
  (begin
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) 
                  (is-some (map-get? trusted-verifiers { verifier: tx-sender }))) 
              ERR-UNAUTHORIZED)
    (map-set nfc-tags
      { nfc-tag-id: nfc-tag-id }
      {
        item-id: item-id,
        is-active: true,
        creation-date: stacks-block-height,
        last-scanned: u0
      }
    )
    (ok true)
  )
)

;; Verify item authenticity
(define-public (verify-item-authenticity 
  (item-id uint)
  (verification-method (string-ascii 50))
  (verifier-location (optional (string-ascii 100)))
  (device-info (optional (string-ascii 200)))
  )
  (let (
    (verification-id (increment-verification-counter))
    (verification-count (increment-item-verification-count item-id))
    (verification-score (calculate-verification-score verification-method tx-sender))
    ;; Simulate item lookup - in real implementation this would check the registry contract
    (item-exists true) ;; This would be replaced with actual item verification
    (verification-result (and item-exists (> verification-score u50)))
  )
    (asserts! item-exists ERR-INVALID-ITEM)
    
    ;; Record the verification
    (map-set verification-records
      { verification-id: verification-id }
      {
        item-id: item-id,
        verifier: tx-sender,
        verification-date: stacks-block-height,
        verification-method: verification-method,
        result: verification-result,
        verifier-location: verifier-location,
        device-info: device-info,
        verification-score: verification-score
      }
    )
    
    ;; Link verification to item
    (map-set item-verifications
      { item-id: item-id, verification-index: (- verification-count u1) }
      { verification-id: verification-id }
    )
    
    ;; Update global counters
    (var-set total-verifications (+ (var-get total-verifications) u1))
    (if verification-result
      (var-set successful-verifications (+ (var-get successful-verifications) u1))
      true
    )
    
    ;; Update verifier stats
    (unwrap-panic (update-verifier-stats tx-sender verification-result))
    
    (ok { verification-id: verification-id, result: verification-result, score: verification-score })
  )
)

;; Verify item by NFC tag
(define-public (verify-by-nfc-tag 
  (nfc-tag-id (string-ascii 100))
  (verifier-location (optional (string-ascii 100)))
  (device-info (optional (string-ascii 200)))
  )
  (match (map-get? nfc-tags { nfc-tag-id: nfc-tag-id })
    tag-info
      (begin
        (asserts! (get is-active tag-info) ERR-VERIFICATION-FAILED)
        ;; Update last scanned time
        (map-set nfc-tags
          { nfc-tag-id: nfc-tag-id }
          (merge tag-info { last-scanned: stacks-block-height })
        )
        ;; Perform verification
        (verify-item-authenticity 
          (get item-id tag-info)
          "NFC"
          verifier-location
          device-info
        )
      )
    ERR-INVALID-ITEM
  )
)

;; Report suspicious item
(define-public (report-suspicious-item 
  (item-id uint)
  (report-details (string-ascii 500))
  (reporter-location (optional (string-ascii 100)))
  )
  (let (
    (verification-id (increment-verification-counter))
    (verification-count (increment-item-verification-count item-id))
  )
    ;; Record as a failed verification with details
    (map-set verification-records
      { verification-id: verification-id }
      {
        item-id: item-id,
        verifier: tx-sender,
        verification-date: stacks-block-height,
        verification-method: "SUSPICIOUS",
        result: false,
        verifier-location: reporter-location,
        device-info: (some (unwrap-panic (as-max-len? report-details u200))),
        verification-score: u0
      }
    )
    
    ;; Link verification to item
    (map-set item-verifications
      { item-id: item-id, verification-index: (- verification-count u1) }
      { verification-id: verification-id }
    )
    
    ;; Update global counters
    (var-set total-verifications (+ (var-get total-verifications) u1))
    
    (ok verification-id)
  )
)

;; read only functions
;; Get verification record
(define-read-only (get-verification-record (verification-id uint))
  (map-get? verification-records { verification-id: verification-id })
)

;; Get verification by item and index
(define-read-only (get-item-verification (item-id uint) (verification-index uint))
  (match (map-get? item-verifications { item-id: item-id, verification-index: verification-index })
    verification-ref 
      (map-get? verification-records { verification-id: (get verification-id verification-ref) })
    none
  )
)

;; Get total verifications for an item
(define-read-only (get-item-total-verifications (item-id uint))
  (match (map-get? item-verification-counts { item-id: item-id })
    count-info (some (get count count-info))
    none
  )
)

;; Get NFC tag information
(define-read-only (get-nfc-tag-info (nfc-tag-id (string-ascii 100)))
  (map-get? nfc-tags { nfc-tag-id: nfc-tag-id })
)

;; Get trusted verifier information
(define-read-only (get-trusted-verifier-info (verifier principal))
  (map-get? trusted-verifiers { verifier: verifier })
)

;; Get verification statistics
(define-read-only (get-verification-stats)
  (let (
    (total (var-get total-verifications))
    (successful (var-get successful-verifications))
  )
    {
      total-verifications: total,
      successful-verifications: successful,
      success-rate: (if (> total u0) (/ (* successful u100) total) u0),
      current-verification-id: (var-get verification-counter)
    }
  )
)

;; Quick authenticity check (simplified version for public use)
(define-read-only (quick-authenticity-check (item-id uint))
  (let (
    (verification-count (get-item-verification-count item-id))
  )
    {
      item-id: item-id,
      total-verifications: verification-count,
      has-verifications: (> verification-count u0),
      last-verified: (if (> verification-count u0) 
                       (get-item-verification item-id (- verification-count u1))
                       none)
    }
  )
)
