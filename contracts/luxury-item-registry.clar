;; title: luxury-item-registry
;; version: 1.0.0
;; summary: Registry for authentic luxury goods with manufacturing details and ownership tracking
;; description: This contract manages the registration and tracking of authentic luxury goods

;; constants
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-ITEM-NOT-FOUND (err u101))
(define-constant ERR-ITEM-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-OWNER (err u103))
(define-constant ERR-ITEM-NOT-AUTHENTIC (err u104))
(define-constant CONTRACT-OWNER tx-sender)

;; data vars
(define-data-var item-counter uint u0)

;; data maps
;; Map to store luxury item details
(define-map luxury-items 
  { item-id: uint }
  {
    brand: (string-ascii 50),
    model: (string-ascii 100),
    manufacturing-date: uint,
    materials: (string-ascii 200),
    craftsmanship-level: (string-ascii 50),
    original-owner: principal,
    current-owner: principal,
    is-authentic: bool,
    registration-date: uint,
    serial-number: (string-ascii 100)
  }
)

;; Map to track ownership history
(define-map ownership-history 
  { item-id: uint, transfer-id: uint }
  {
    from-owner: principal,
    to-owner: principal,
    transfer-date: uint,
    transfer-price: (optional uint)
  }
)

;; Map to track transfer counters for each item
(define-map transfer-counters { item-id: uint } { counter: uint })

;; Map for authorized brand representatives
(define-map authorized-brands { brand-rep: principal } { brand-name: (string-ascii 50), is-active: bool })

;; private functions
(define-private (is-authorized-brand (caller principal))
  (match (map-get? authorized-brands { brand-rep: caller })
    brand-info (get is-active brand-info)
    false
  )
)

(define-private (increment-item-counter)
  (let ((current-count (var-get item-counter)))
    (var-set item-counter (+ current-count u1))
    current-count
  )
)

(define-private (get-next-transfer-id (item-id uint))
  (match (map-get? transfer-counters { item-id: item-id })
    transfer-info (get counter transfer-info)
    u0
  )
)

(define-private (increment-transfer-counter (item-id uint))
  (let ((current-count (get-next-transfer-id item-id)))
    (map-set transfer-counters { item-id: item-id } { counter: (+ current-count u1) })
    current-count
  )
)

;; public functions
;; Register a new authorized brand representative
(define-public (register-brand-representative (brand-rep principal) (brand-name (string-ascii 50)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set authorized-brands 
      { brand-rep: brand-rep } 
      { brand-name: brand-name, is-active: true }
    )
    (ok true)
  )
)

;; Deactivate a brand representative
(define-public (deactivate-brand-representative (brand-rep principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (match (map-get? authorized-brands { brand-rep: brand-rep })
      brand-info 
        (begin
          (map-set authorized-brands 
            { brand-rep: brand-rep }
            { brand-name: (get brand-name brand-info), is-active: false }
          )
          (ok true)
        )
      ERR-ITEM-NOT-FOUND
    )
  )
)

;; Register a new luxury item
(define-public (register-luxury-item 
  (brand (string-ascii 50))
  (model (string-ascii 100))
  (manufacturing-date uint)
  (materials (string-ascii 200))
  (craftsmanship-level (string-ascii 50))
  (serial-number (string-ascii 100))
  (original-owner principal)
  )
  (let ((new-item-id (+ (var-get item-counter) u1)))
    (asserts! (is-authorized-brand tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-none (map-get? luxury-items { item-id: new-item-id })) ERR-ITEM-ALREADY-EXISTS)
    
    (map-set luxury-items 
      { item-id: new-item-id }
      {
        brand: brand,
        model: model,
        manufacturing-date: manufacturing-date,
        materials: materials,
        craftsmanship-level: craftsmanship-level,
        original-owner: original-owner,
        current-owner: original-owner,
        is-authentic: true,
        registration-date: stacks-block-height,
        serial-number: serial-number
      }
    )
    
    (var-set item-counter new-item-id)
    (map-set transfer-counters { item-id: new-item-id } { counter: u0 })
    (ok new-item-id)
  )
)

;; Transfer ownership of a luxury item
(define-public (transfer-ownership (item-id uint) (new-owner principal) (transfer-price (optional uint)))
  (match (map-get? luxury-items { item-id: item-id })
    item-info 
      (begin
        (asserts! (is-eq tx-sender (get current-owner item-info)) ERR-INVALID-OWNER)
        (asserts! (get is-authentic item-info) ERR-ITEM-NOT-AUTHENTIC)
        
        (let ((transfer-id (increment-transfer-counter item-id)))
          ;; Record ownership transfer history
          (map-set ownership-history 
            { item-id: item-id, transfer-id: transfer-id }
            {
              from-owner: tx-sender,
              to-owner: new-owner,
              transfer-date: stacks-block-height,
              transfer-price: transfer-price
            }
          )
          
          ;; Update current owner
          (map-set luxury-items 
            { item-id: item-id }
            (merge item-info { current-owner: new-owner })
          )
          
          (ok transfer-id)
        )
      )
    ERR-ITEM-NOT-FOUND
  )
)

;; Mark an item as counterfeit (only contract owner can do this)
(define-public (mark-as-counterfeit (item-id uint))
  (match (map-get? luxury-items { item-id: item-id })
    item-info 
      (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
        (map-set luxury-items 
          { item-id: item-id }
          (merge item-info { is-authentic: false })
        )
        (ok true)
      )
    ERR-ITEM-NOT-FOUND
  )
)

;; read only functions
;; Get luxury item details
(define-read-only (get-luxury-item (item-id uint))
  (map-get? luxury-items { item-id: item-id })
)

;; Get ownership history for an item
(define-read-only (get-ownership-history (item-id uint) (transfer-id uint))
  (map-get? ownership-history { item-id: item-id, transfer-id: transfer-id })
)

;; Get total number of transfers for an item
(define-read-only (get-transfer-count (item-id uint))
  (match (map-get? transfer-counters { item-id: item-id })
    transfer-info (some (get counter transfer-info))
    none
  )
)

;; Check if an item is authentic
(define-read-only (is-item-authentic (item-id uint))
  (match (map-get? luxury-items { item-id: item-id })
    item-info (some (get is-authentic item-info))
    none
  )
)

;; Get current item counter
(define-read-only (get-current-item-count)
  (var-get item-counter)
)

;; Check if a principal is an authorized brand representative
(define-read-only (check-brand-authorization (brand-rep principal))
  (match (map-get? authorized-brands { brand-rep: brand-rep })
    brand-info (some { brand-name: (get brand-name brand-info), is-active: (get is-active brand-info) })
    none
  )
)
