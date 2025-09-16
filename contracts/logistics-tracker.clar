;; Logistics Tracker Contract
;; This contract manages shipments and logistics tracking throughout the supply chain
;; Monitors real-time location, condition data, delivery confirmations, and dispute resolution

;; Define constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-SHIPMENT-NOT-FOUND (err u201))
(define-constant ERR-INVALID-STATUS (err u202))
(define-constant ERR-ALREADY-DELIVERED (err u203))
(define-constant ERR-INVALID-RECIPIENT (err u204))
(define-constant ERR-DISPUTE-NOT-FOUND (err u205))
(define-constant ERR-ALREADY-RESOLVED (err u206))

;; Shipment status enum
(define-constant STATUS-CREATED u1)
(define-constant STATUS-PICKED-UP u2)
(define-constant STATUS-IN-TRANSIT u3)
(define-constant STATUS-OUT-FOR-DELIVERY u4)
(define-constant STATUS-DELIVERED u5)
(define-constant STATUS-FAILED-DELIVERY u6)
(define-constant STATUS-RETURNED u7)

;; Condition alert levels
(define-constant ALERT-NONE u0)
(define-constant ALERT-WARNING u1)
(define-constant ALERT-CRITICAL u2)

;; Data variables
(define-data-var next-shipment-id uint u1)
(define-data-var next-dispute-id uint u1)
(define-data-var next-location-update-id uint u1)

;; Shipment data structure
(define-map shipments
  { shipment-id: uint }
  {
    product-id: uint,
    sender: principal,
    recipient: principal,
    carrier: (optional principal),
    origin: (string-ascii 100),
    destination: (string-ascii 100),
    current-location: (string-ascii 100),
    current-status: uint,
    created-at: uint,
    estimated-delivery: (optional uint),
    actual-delivery: (optional uint),
    tracking-number: (string-ascii 50),
    is-active: bool,
    priority: uint,
    insurance-value: (optional uint)
  }
)

;; Location updates tracking
(define-map location-updates
  { shipment-id: uint, update-id: uint }
  {
    timestamp: uint,
    location: (string-ascii 100),
    coordinates: (optional (string-ascii 50)),
    status: uint,
    operator: principal,
    notes: (string-ascii 300),
    estimated-arrival: (optional uint)
  }
)

;; Environmental condition monitoring
(define-map condition-monitoring
  { shipment-id: uint, reading-id: uint }
  {
    timestamp: uint,
    temperature: (optional int),
    humidity: (optional uint),
    shock-level: (optional uint),
    alert-level: uint,
    sensor-id: (string-ascii 50),
    recorded-by: principal,
    notes: (optional (string-ascii 200))
  }
)

;; Delivery confirmations
(define-map delivery-confirmations
  { shipment-id: uint }
  {
    delivered-at: uint,
    delivered-to: principal,
    delivery-location: (string-ascii 100),
    signature-hash: (string-ascii 64),
    photo-hash: (optional (string-ascii 64)),
    condition-notes: (string-ascii 300),
    confirmed-by: principal,
    satisfaction-rating: (optional uint)
  }
)

;; Dispute management
(define-map disputes
  { dispute-id: uint }
  {
    shipment-id: uint,
    raised-by: principal,
    dispute-type: (string-ascii 50),
    description: (string-ascii 500),
    evidence-hash: (optional (string-ascii 64)),
    status: (string-ascii 20),
    created-at: uint,
    resolved-at: (optional uint),
    resolved-by: (optional principal),
    resolution: (optional (string-ascii 300)),
    compensation: (optional uint)
  }
)

;; Counter for readings
(define-data-var next-reading-id uint u1)

;; Read-only functions

;; Get shipment information
(define-read-only (get-shipment (shipment-id uint))
  (map-get? shipments { shipment-id: shipment-id })
)

;; Get location update
(define-read-only (get-location-update (shipment-id uint) (update-id uint))
  (map-get? location-updates { shipment-id: shipment-id, update-id: update-id })
)

;; Get condition reading
(define-read-only (get-condition-reading (shipment-id uint) (reading-id uint))
  (map-get? condition-monitoring { shipment-id: shipment-id, reading-id: reading-id })
)

;; Get delivery confirmation
(define-read-only (get-delivery-confirmation (shipment-id uint))
  (map-get? delivery-confirmations { shipment-id: shipment-id })
)

;; Get dispute information
(define-read-only (get-dispute (dispute-id uint))
  (map-get? disputes { dispute-id: dispute-id })
)

;; Check if user is authorized to update shipment
(define-read-only (is-authorized-for-shipment (shipment-id uint) (user principal))
  (match (get-shipment shipment-id)
    shipment (or 
              (is-eq (get sender shipment) user)
              (is-eq (get recipient shipment) user)
              (match (get carrier shipment) carrier (is-eq carrier user) false)
              (is-eq CONTRACT-OWNER user))
    false
  )
)

;; Get shipment count
(define-read-only (get-shipment-count)
  (- (var-get next-shipment-id) u1)
)

;; Check shipment status
(define-read-only (is-shipment-delivered (shipment-id uint))
  (match (get-shipment shipment-id)
    shipment (is-eq (get current-status shipment) STATUS-DELIVERED)
    false
  )
)

;; Public functions

;; Create a new shipment
(define-public (create-shipment
  (product-id uint)
  (recipient principal)
  (origin (string-ascii 100))
  (destination (string-ascii 100))
  (estimated-delivery (optional uint))
  (priority uint)
  (insurance-value (optional uint)))
  (let 
    ((shipment-id (var-get next-shipment-id))
     (tracking-number (concat "TRK" (int-to-ascii shipment-id))))
    
    (asserts! (not (is-eq tx-sender recipient)) ERR-INVALID-RECIPIENT)
    (asserts! (> (len origin) u0) ERR-INVALID-STATUS)
    (asserts! (> (len destination) u0) ERR-INVALID-STATUS)
    (asserts! (and (>= priority u1) (<= priority u5)) ERR-INVALID-STATUS)
    
    ;; Create shipment record
    (map-set shipments
      { shipment-id: shipment-id }
      {
        product-id: product-id,
        sender: tx-sender,
        recipient: recipient,
        carrier: none,
        origin: origin,
        destination: destination,
        current-location: origin,
        current-status: STATUS-CREATED,
        created-at: stacks-block-height,
        estimated-delivery: estimated-delivery,
        actual-delivery: none,
        tracking-number: tracking-number,
        is-active: true,
        priority: priority,
        insurance-value: insurance-value
      }
    )
    
    ;; Create initial location update
    (map-set location-updates
      { shipment-id: shipment-id, update-id: u1 }
      {
        timestamp: stacks-block-height,
        location: origin,
        coordinates: none,
        status: STATUS-CREATED,
        operator: tx-sender,
        notes: "Shipment created and ready for pickup",
        estimated-arrival: estimated-delivery
      }
    )
    
    ;; Increment shipment counter
    (var-set next-shipment-id (+ shipment-id u1))
    (var-set next-location-update-id u2)
    (ok shipment-id)
  )
)

;; Assign carrier to shipment
(define-public (assign-carrier (shipment-id uint) (carrier principal))
  (let 
    ((shipment (unwrap! (get-shipment shipment-id) ERR-SHIPMENT-NOT-FOUND)))
    
    (asserts! (is-eq (get sender shipment) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active shipment) ERR-INVALID-STATUS)
    (asserts! (not (is-eq (get current-status shipment) STATUS-DELIVERED)) ERR-ALREADY-DELIVERED)
    
    ;; Update shipment with carrier
    (map-set shipments
      { shipment-id: shipment-id }
      (merge shipment { carrier: (some carrier) })
    )
    (ok true)
  )
)

;; Update shipment location and status
(define-public (update-location
  (shipment-id uint)
  (new-location (string-ascii 100))
  (coordinates (optional (string-ascii 50)))
  (new-status uint)
  (notes (string-ascii 300))
  (estimated-arrival (optional uint)))
  (let 
    ((shipment (unwrap! (get-shipment shipment-id) ERR-SHIPMENT-NOT-FOUND))
     (update-id (var-get next-location-update-id)))
    
    (asserts! (is-authorized-for-shipment shipment-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active shipment) ERR-INVALID-STATUS)
    (asserts! (not (is-eq (get current-status shipment) STATUS-DELIVERED)) ERR-ALREADY-DELIVERED)
    (asserts! (and (>= new-status STATUS-CREATED) (<= new-status STATUS-RETURNED)) ERR-INVALID-STATUS)
    
    ;; Update shipment location and status
    (map-set shipments
      { shipment-id: shipment-id }
      (merge shipment { 
        current-location: new-location,
        current-status: new-status
      })
    )
    
    ;; Record location update
    (map-set location-updates
      { shipment-id: shipment-id, update-id: update-id }
      {
        timestamp: stacks-block-height,
        location: new-location,
        coordinates: coordinates,
        status: new-status,
        operator: tx-sender,
        notes: notes,
        estimated-arrival: estimated-arrival
      }
    )
    
    ;; Increment update counter
    (var-set next-location-update-id (+ update-id u1))
    (ok update-id)
  )
)

;; Record environmental condition
(define-public (record-condition
  (shipment-id uint)
  (temperature (optional int))
  (humidity (optional uint))
  (shock-level (optional uint))
  (sensor-id (string-ascii 50))
  (notes (optional (string-ascii 200))))
  (let 
    ((shipment (unwrap! (get-shipment shipment-id) ERR-SHIPMENT-NOT-FOUND))
     (reading-id (var-get next-reading-id))
     (alert-level (calculate-alert-level temperature humidity shock-level)))
    
    (asserts! (is-authorized-for-shipment shipment-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active shipment) ERR-INVALID-STATUS)
    (asserts! (not (is-eq (get current-status shipment) STATUS-DELIVERED)) ERR-ALREADY-DELIVERED)
    
    ;; Record condition monitoring
    (map-set condition-monitoring
      { shipment-id: shipment-id, reading-id: reading-id }
      {
        timestamp: stacks-block-height,
        temperature: temperature,
        humidity: humidity,
        shock-level: shock-level,
        alert-level: alert-level,
        sensor-id: sensor-id,
        recorded-by: tx-sender,
        notes: notes
      }
    )
    
    ;; Increment reading counter
    (var-set next-reading-id (+ reading-id u1))
    (ok reading-id)
  )
)

;; Helper function to calculate alert level
(define-read-only (calculate-alert-level 
  (temperature (optional int))
  (humidity (optional uint))
  (shock-level (optional uint)))
  (let 
    ((temp-alert (match temperature temp (if (or (< temp -10) (> temp 40)) ALERT-CRITICAL ALERT-NONE) ALERT-NONE))
     (humidity-alert (match humidity hum (if (> hum u90) ALERT-WARNING ALERT-NONE) ALERT-NONE))
     (shock-alert (match shock-level shock (if (> shock u8) ALERT-CRITICAL ALERT-NONE) ALERT-NONE)))
    (if (or (is-eq temp-alert ALERT-CRITICAL) (is-eq shock-alert ALERT-CRITICAL))
        ALERT-CRITICAL
        (if (is-eq humidity-alert ALERT-WARNING)
            ALERT-WARNING
            ALERT-NONE))
  )
)

;; Confirm delivery
(define-public (confirm-delivery
  (shipment-id uint)
  (delivery-location (string-ascii 100))
  (signature-hash (string-ascii 64))
  (photo-hash (optional (string-ascii 64)))
  (condition-notes (string-ascii 300))
  (satisfaction-rating (optional uint)))
  (let 
    ((shipment (unwrap! (get-shipment shipment-id) ERR-SHIPMENT-NOT-FOUND)))
    
    (asserts! (is-eq (get recipient shipment) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active shipment) ERR-INVALID-STATUS)
    (asserts! (not (is-eq (get current-status shipment) STATUS-DELIVERED)) ERR-ALREADY-DELIVERED)
    
    ;; Update shipment as delivered
    (map-set shipments
      { shipment-id: shipment-id }
      (merge shipment { 
        current-status: STATUS-DELIVERED,
        actual-delivery: (some stacks-block-height)
      })
    )
    
    ;; Record delivery confirmation
    (map-set delivery-confirmations
      { shipment-id: shipment-id }
      {
        delivered-at: stacks-block-height,
        delivered-to: tx-sender,
        delivery-location: delivery-location,
        signature-hash: signature-hash,
        photo-hash: photo-hash,
        condition-notes: condition-notes,
        confirmed-by: tx-sender,
        satisfaction-rating: satisfaction-rating
      }
    )
    (ok true)
  )
)

;; Create a dispute
(define-public (create-dispute
  (shipment-id uint)
  (dispute-type (string-ascii 50))
  (description (string-ascii 500))
  (evidence-hash (optional (string-ascii 64))))
  (let 
    ((shipment (unwrap! (get-shipment shipment-id) ERR-SHIPMENT-NOT-FOUND))
     (dispute-id (var-get next-dispute-id)))
    
    (asserts! (or 
                (is-eq (get sender shipment) tx-sender)
                (is-eq (get recipient shipment) tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (> (len description) u0) ERR-INVALID-STATUS)
    
    ;; Create dispute record
    (map-set disputes
      { dispute-id: dispute-id }
      {
        shipment-id: shipment-id,
        raised-by: tx-sender,
        dispute-type: dispute-type,
        description: description,
        evidence-hash: evidence-hash,
        status: "Open",
        created-at: stacks-block-height,
        resolved-at: none,
        resolved-by: none,
        resolution: none,
        compensation: none
      }
    )
    
    ;; Increment dispute counter
    (var-set next-dispute-id (+ dispute-id u1))
    (ok dispute-id)
  )
)

;; Resolve dispute (only contract owner or authorized party)
(define-public (resolve-dispute
  (dispute-id uint)
  (resolution (string-ascii 300))
  (compensation (optional uint)))
  (let 
    ((dispute (unwrap! (get-dispute dispute-id) ERR-DISPUTE-NOT-FOUND)))
    
    (asserts! (is-eq CONTRACT-OWNER tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status dispute) "Open") ERR-ALREADY-RESOLVED)
    
    ;; Update dispute as resolved
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute {
        status: "Resolved",
        resolved-at: (some stacks-block-height),
        resolved-by: (some tx-sender),
        resolution: (some resolution),
        compensation: compensation
      })
    )
    (ok true)
  )
)

;; Deactivate shipment (for cancellations)
(define-public (deactivate-shipment (shipment-id uint) (reason (string-ascii 200)))
  (let 
    ((shipment (unwrap! (get-shipment shipment-id) ERR-SHIPMENT-NOT-FOUND)))
    
    (asserts! (is-eq (get sender shipment) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active shipment) ERR-INVALID-STATUS)
    (asserts! (not (is-eq (get current-status shipment) STATUS-DELIVERED)) ERR-ALREADY-DELIVERED)
    
    ;; Deactivate shipment
    (map-set shipments
      { shipment-id: shipment-id }
      (merge shipment { is-active: false })
    )
    (ok true)
  )
)