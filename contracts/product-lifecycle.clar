;; Product Lifecycle Management Contract
;; This contract manages the complete lifecycle of products from creation to disposal
;; Tracks manufacturing stages, quality certifications, ownership transfers, and compliance records

;; Define constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-PRODUCT-NOT-FOUND (err u101))
(define-constant ERR-STAGE-NOT-FOUND (err u102))
(define-constant ERR-INVALID-STAGE (err u103))
(define-constant ERR-ALREADY-EXISTS (err u104))
(define-constant ERR-INVALID-OWNER (err u105))

;; Product stages enum
(define-constant STAGE-CREATED u1)
(define-constant STAGE-MATERIALS-SOURCED u2)
(define-constant STAGE-MANUFACTURING u3)
(define-constant STAGE-QUALITY-TESTED u4)
(define-constant STAGE-PACKAGED u5)
(define-constant STAGE-SHIPPED u6)
(define-constant STAGE-DELIVERED u7)
(define-constant STAGE-DISPOSED u8)

;; Data variables
(define-data-var next-product-id uint u1)

;; Product data structure
(define-map products
  { product-id: uint }
  {
    name: (string-ascii 100),
    description: (string-ascii 500),
    manufacturer: principal,
    current-owner: principal,
    current-stage: uint,
    created-at: uint,
    origin-location: (string-ascii 100),
    batch-number: (string-ascii 50),
    is-active: bool
  }
)

;; Product stages tracking
(define-map product-stages
  { product-id: uint, stage: uint }
  {
    timestamp: uint,
    location: (string-ascii 100),
    operator: principal,
    notes: (string-ascii 300),
    quality-score: (optional uint),
    certifications: (list 5 (string-ascii 100))
  }
)

;; Quality records
(define-map quality-records
  { product-id: uint, test-id: uint }
  {
    test-type: (string-ascii 50),
    result: (string-ascii 20),
    score: uint,
    tester: principal,
    timestamp: uint,
    certified: bool,
    notes: (string-ascii 200)
  }
)

;; Compliance records
(define-map compliance-records
  { product-id: uint, regulation: (string-ascii 50) }
  {
    status: (string-ascii 20),
    verified-by: principal,
    verification-date: uint,
    expiry-date: (optional uint),
    certificate-hash: (string-ascii 64),
    notes: (string-ascii 200)
  }
)

;; Ownership transfer history
(define-map ownership-history
  { product-id: uint, transfer-id: uint }
  {
    from-owner: principal,
    to-owner: principal,
    timestamp: uint,
    reason: (string-ascii 100),
    price: (optional uint),
    transfer-hash: (string-ascii 64)
  }
)

;; Counter maps
(define-data-var next-test-id uint u1)
(define-data-var next-transfer-id uint u1)

;; Read-only functions

;; Get product information
(define-read-only (get-product (product-id uint))
  (map-get? products { product-id: product-id })
)

;; Get product stage information
(define-read-only (get-product-stage (product-id uint) (stage uint))
  (map-get? product-stages { product-id: product-id, stage: stage })
)

;; Get quality record
(define-read-only (get-quality-record (product-id uint) (test-id uint))
  (map-get? quality-records { product-id: product-id, test-id: test-id })
)

;; Get compliance record
(define-read-only (get-compliance-record (product-id uint) (regulation (string-ascii 50)))
  (map-get? compliance-records { product-id: product-id, regulation: regulation })
)

;; Get ownership history
(define-read-only (get-ownership-record (product-id uint) (transfer-id uint))
  (map-get? ownership-history { product-id: product-id, transfer-id: transfer-id })
)

;; Check if user is authorized to modify product
(define-read-only (is-authorized (product-id uint) (user principal))
  (match (get-product product-id)
    product (or 
              (is-eq (get current-owner product) user)
              (is-eq (get manufacturer product) user)
              (is-eq CONTRACT-OWNER user))
    false
  )
)

;; Get current product count
(define-read-only (get-product-count)
  (- (var-get next-product-id) u1)
)

;; Public functions

;; Register a new product
(define-public (register-product 
  (name (string-ascii 100))
  (description (string-ascii 500))
  (origin-location (string-ascii 100))
  (batch-number (string-ascii 50)))
  (let 
    ((product-id (var-get next-product-id)))
    (asserts! (> (len name) u0) ERR-INVALID-STAGE)
    (asserts! (> (len batch-number) u0) ERR-INVALID-STAGE)
    
    ;; Create product record
    (map-set products 
      { product-id: product-id }
      {
        name: name,
        description: description,
        manufacturer: tx-sender,
        current-owner: tx-sender,
        current-stage: STAGE-CREATED,
        created-at: stacks-block-height,
        origin-location: origin-location,
        batch-number: batch-number,
        is-active: true
      }
    )
    
    ;; Create initial stage record
    (map-set product-stages
      { product-id: product-id, stage: STAGE-CREATED }
      {
        timestamp: stacks-block-height,
        location: origin-location,
        operator: tx-sender,
        notes: "Product created and registered",
        quality-score: none,
        certifications: (list)
      }
    )
    
    ;; Increment product counter
    (var-set next-product-id (+ product-id u1))
    (ok product-id)
  )
)

;; Update product stage
(define-public (update-stage 
  (product-id uint)
  (new-stage uint)
  (location (string-ascii 100))
  (notes (string-ascii 300))
  (quality-score (optional uint))
  (certifications (list 5 (string-ascii 100))))
  (let 
    ((product (unwrap! (get-product product-id) ERR-PRODUCT-NOT-FOUND)))
    
    ;; Check authorization
    (asserts! (is-authorized product-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active product) ERR-INVALID-STAGE)
    (asserts! (and (>= new-stage STAGE-CREATED) (<= new-stage STAGE-DISPOSED)) ERR-INVALID-STAGE)
    (asserts! (> new-stage (get current-stage product)) ERR-INVALID-STAGE)
    
    ;; Update product stage
    (map-set products
      { product-id: product-id }
      (merge product { current-stage: new-stage })
    )
    
    ;; Record stage information
    (map-set product-stages
      { product-id: product-id, stage: new-stage }
      {
        timestamp: stacks-block-height,
        location: location,
        operator: tx-sender,
        notes: notes,
        quality-score: quality-score,
        certifications: certifications
      }
    )
    (ok true)
  )
)

;; Transfer ownership
(define-public (transfer-ownership 
  (product-id uint)
  (new-owner principal)
  (reason (string-ascii 100))
  (price (optional uint)))
  (let 
    ((product (unwrap! (get-product product-id) ERR-PRODUCT-NOT-FOUND))
     (transfer-id (var-get next-transfer-id)))
    
    ;; Check authorization
    (asserts! (is-eq (get current-owner product) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active product) ERR-INVALID-STAGE)
    (asserts! (not (is-eq tx-sender new-owner)) ERR-INVALID-OWNER)
    
    ;; Update product owner
    (map-set products
      { product-id: product-id }
      (merge product { current-owner: new-owner })
    )
    
    ;; Record ownership transfer
    (map-set ownership-history
      { product-id: product-id, transfer-id: transfer-id }
      {
        from-owner: tx-sender,
        to-owner: new-owner,
        timestamp: stacks-block-height,
        reason: reason,
        price: price,
        transfer-hash: "0x0000000000000000000000000000000000000000000000000000000000000000"
      }
    )
    
    ;; Increment transfer counter
    (var-set next-transfer-id (+ transfer-id u1))
    (ok transfer-id)
  )
)

;; Record quality test
(define-public (record-quality-test
  (product-id uint)
  (test-type (string-ascii 50))
  (result (string-ascii 20))
  (score uint)
  (notes (string-ascii 200)))
  (let 
    ((product (unwrap! (get-product product-id) ERR-PRODUCT-NOT-FOUND))
     (test-id (var-get next-test-id)))
    
    ;; Check authorization
    (asserts! (is-authorized product-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active product) ERR-INVALID-STAGE)
    (asserts! (<= score u100) ERR-INVALID-STAGE)
    
    ;; Record quality test
    (map-set quality-records
      { product-id: product-id, test-id: test-id }
      {
        test-type: test-type,
        result: result,
        score: score,
        tester: tx-sender,
        timestamp: stacks-block-height,
        certified: (>= score u80),
        notes: notes
      }
    )
    
    ;; Increment test counter
    (var-set next-test-id (+ test-id u1))
    (ok test-id)
  )
)

;; Record compliance status
(define-public (record-compliance
  (product-id uint)
  (regulation (string-ascii 50))
  (status (string-ascii 20))
  (expiry-date (optional uint))
  (certificate-hash (string-ascii 64))
  (notes (string-ascii 200)))
  (let 
    ((product (unwrap! (get-product product-id) ERR-PRODUCT-NOT-FOUND)))
    
    ;; Check authorization
    (asserts! (is-authorized product-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active product) ERR-INVALID-STAGE)
    
    ;; Record compliance
    (map-set compliance-records
      { product-id: product-id, regulation: regulation }
      {
        status: status,
        verified-by: tx-sender,
        verification-date: stacks-block-height,
        expiry-date: expiry-date,
        certificate-hash: certificate-hash,
        notes: notes
      }
    )
    (ok true)
  )
)

;; Deactivate product (for recalls or end of life)
(define-public (deactivate-product (product-id uint) (reason (string-ascii 200)))
  (let 
    ((product (unwrap! (get-product product-id) ERR-PRODUCT-NOT-FOUND)))
    
    ;; Check authorization
    (asserts! (is-authorized product-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active product) ERR-INVALID-STAGE)
    
    ;; Deactivate product
    (map-set products
      { product-id: product-id }
      (merge product { is-active: false, current-stage: STAGE-DISPOSED })
    )
    
    ;; Record disposal stage
    (map-set product-stages
      { product-id: product-id, stage: STAGE-DISPOSED }
      {
        timestamp: stacks-block-height,
        location: "N/A",
        operator: tx-sender,
        notes: reason,
        quality-score: none,
        certifications: (list)
      }
    )
    (ok true)
  )
)