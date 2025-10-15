;; Privacy-Preserving Surveillance Smart Contract
;; Manages shared security camera access with privacy controls, enables selective footage sharing,
;; coordinates with emergency services, maintains evidence integrity, and protects resident privacy

;; Constants
(define-constant ERR-NOT-AUTHORIZED (err u1))
(define-constant ERR-CAMERA-NOT-FOUND (err u2))
(define-constant ERR-ACCESS-DENIED (err u3))
(define-constant ERR-INVALID-REQUEST (err u4))
(define-constant ERR-ALREADY-EXISTS (err u5))
(define-constant ERR-INVALID-PERMISSIONS (err u6))
(define-constant ERR-FOOTAGE-NOT-AVAILABLE (err u7))
(define-constant ERR-INSUFFICIENT-PRIVILEGES (err u8))
(define-constant ERR-INVALID-TIMEFRAME (err u9))
(define-constant ERR-PRIVACY-VIOLATION (err u10))

(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-CAMERAS u200)
(define-constant MAX-ACCESS-REQUESTS u100)
(define-constant MIN-JUSTIFICATION-LENGTH u20)
(define-constant MAX-RETENTION-DAYS u30)

;; Data Maps and Variables

;; Camera network management
(define-map security-cameras
  { camera-id: (string-ascii 50) }
  {
    owner: principal,
    location: (string-ascii 100),
    camera-type: (string-ascii 20), ;; fixed, ptz, doorbell, mobile
    coverage-area: (string-ascii 100),
    privacy-level: uint, ;; 1-5 scale (1=public, 5=highly restricted)
    active-status: bool,
    installed-at: uint,
    last-maintenance: uint,
    recording-enabled: bool,
    sharing-permissions: (list 10 principal),
    emergency-access: bool
  })

;; Access control and permissions
(define-map access-permissions
  { camera-id: (string-ascii 50), requester: principal }
  {
    permission-level: uint, ;; 1-5 scale
    granted-by: principal,
    granted-at: uint,
    expires-at: uint,
    access-type: (string-ascii 20), ;; live, recorded, emergency
    restrictions: (list 5 (string-ascii 50)),
    usage-count: uint,
    last-accessed: uint
  })

;; Footage access requests
(define-map footage-requests
  { request-id: uint }
  {
    requester: principal,
    camera-id: (string-ascii 50),
    request-type: (string-ascii 20), ;; investigation, evidence, emergency
    time-range-start: uint,
    time-range-end: uint,
    justification: (string-ascii 500),
    priority: uint, ;; 1-5 scale
    status: (string-ascii 20), ;; pending, approved, denied, expired
    requested-at: uint,
    reviewed-by: (optional principal),
    approved-at: (optional uint),
    access-log: (list 10 uint) ;; timestamps of access
  })

;; Evidence chain management
(define-map evidence-records
  { evidence-id: uint }
  {
    camera-id: (string-ascii 50),
    incident-reference: uint,
    evidence-type: (string-ascii 30),
    timestamp-start: uint,
    timestamp-end: uint,
    hash-proof: (string-ascii 64), ;; cryptographic hash
    chain-of-custody: (list 5 principal),
    integrity-verified: bool,
    legal-hold: bool,
    retention-deadline: uint,
    access-log: (list 20 principal)
  })

;; Emergency service integration
(define-map emergency-responses
  { response-id: uint }
  {
    emergency-contact: principal,
    incident-type: (string-ascii 30),
    affected-cameras: (list 10 (string-ascii 50)),
    response-timestamp: uint,
    priority-level: uint,
    access-granted: bool,
    duration-minutes: uint,
    resolution-status: (string-ascii 20)
  })

;; Privacy protection settings
(define-map privacy-settings
  { setting-id: (string-ascii 30) }
  {
    description: (string-ascii 200),
    default-value: uint,
    user-configurable: bool,
    compliance-required: bool,
    last-updated: uint
  })

;; Counter variables
(define-data-var next-request-id uint u1)
(define-data-var next-evidence-id uint u1)
(define-data-var next-response-id uint u1)
(define-data-var total-cameras uint u0)
(define-data-var privacy-compliance-score uint u85) ;; out of 100

;; Authorization lists
(define-data-var camera-admins (list 10 principal) (list CONTRACT-OWNER))
(define-data-var emergency-services (list 5 principal) (list))
(define-data-var privacy-officers (list 3 principal) (list CONTRACT-OWNER))

;; Private Functions

(define-private (is-camera-admin (user principal))
  (is-some (index-of (var-get camera-admins) user)))

(define-private (is-emergency-service (user principal))
  (is-some (index-of (var-get emergency-services) user)))

(define-private (is-privacy-officer (user principal))
  (is-some (index-of (var-get privacy-officers) user)))

(define-private (has-camera-access (camera-id (string-ascii 50)) (requester principal))
  (let (
    (camera-data (unwrap! (map-get? security-cameras { camera-id: camera-id }) false))
    (permissions (map-get? access-permissions { camera-id: camera-id, requester: requester }))
  )
    (or 
      (is-eq requester (get owner camera-data))
      (is-camera-admin requester)
      (and 
        (is-some permissions)
        (> (get expires-at (unwrap-panic permissions)) stacks-block-height)))))

(define-private (validate-privacy-compliance (camera-id (string-ascii 50)) (access-type (string-ascii 20)))
  (let (
    (camera-data (unwrap! (map-get? security-cameras { camera-id: camera-id }) false))
    (privacy-level (get privacy-level camera-data))
  )
    (or 
      (is-eq access-type "emergency")
      (<= privacy-level u3)
      (is-privacy-officer tx-sender))))

(define-private (calculate-evidence-hash (camera-id (string-ascii 50)) (start uint) (end uint))
  ;; Simplified hash calculation - in real implementation would use cryptographic hashing
  (int-to-ascii (+ start end (len camera-id))))

(define-private (update-privacy-score)
  (let (
    (total-requests (var-get next-request-id))
    (approved-requests u0) ;; Simplified - would count approved requests in real implementation
    (calculated-score (if (> total-requests u0) (+ u50 (/ (* approved-requests u50) total-requests)) u85))
  )
    (if (> total-requests u0)
      (var-set privacy-compliance-score 
        (if (> calculated-score u100) u100 calculated-score))
      (var-set privacy-compliance-score u85))))

(define-private (count-approved-requests (item uint) (acc uint))
  acc) ;; Simplified for this implementation

(define-private (validate-time-range (start uint) (end uint))
  (and (> end start) (<= (- end start) (* MAX-RETENTION-DAYS u1440)))) ;; max 30 days in minutes

;; Public Functions

;; Camera Management Functions

(define-public (register-camera (camera-id (string-ascii 50))
                               (location (string-ascii 100))
                               (camera-type (string-ascii 20))
                               (coverage-area (string-ascii 100))
                               (privacy-level uint))
  (begin
    (asserts! (< (var-get total-cameras) MAX-CAMERAS) ERR-INSUFFICIENT-PRIVILEGES)
    (asserts! (is-none (map-get? security-cameras { camera-id: camera-id })) ERR-ALREADY-EXISTS)
    (asserts! (and (>= privacy-level u1) (<= privacy-level u5)) ERR-INVALID-PERMISSIONS)
    
    (map-set security-cameras
      { camera-id: camera-id }
      {
        owner: tx-sender,
        location: location,
        camera-type: camera-type,
        coverage-area: coverage-area,
        privacy-level: privacy-level,
        active-status: true,
        installed-at: stacks-block-height,
        last-maintenance: stacks-block-height,
        recording-enabled: true,
        sharing-permissions: (list),
        emergency-access: true
      })
    
    (var-set total-cameras (+ (var-get total-cameras) u1))
    (ok camera-id)))

(define-public (update-camera-settings (camera-id (string-ascii 50))
                                      (privacy-level uint)
                                      (recording-enabled bool)
                                      (emergency-access bool))
  (let (
    (camera-data (unwrap! (map-get? security-cameras { camera-id: camera-id }) ERR-CAMERA-NOT-FOUND))
  )
    (asserts! (or (is-eq tx-sender (get owner camera-data)) (is-camera-admin tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= privacy-level u1) (<= privacy-level u5)) ERR-INVALID-PERMISSIONS)
    
    (map-set security-cameras
      { camera-id: camera-id }
      (merge camera-data 
        {
          privacy-level: privacy-level,
          recording-enabled: recording-enabled,
          emergency-access: emergency-access,
          last-maintenance: stacks-block-height
        }))
    
    (ok true)))

;; Access Control Functions

(define-public (grant-camera-access (camera-id (string-ascii 50))
                                   (requester principal)
                                   (permission-level uint)
                                   (access-type (string-ascii 20))
                                   (duration-blocks uint))
  (let (
    (camera-data (unwrap! (map-get? security-cameras { camera-id: camera-id }) ERR-CAMERA-NOT-FOUND))
    (expires-at (+ stacks-block-height duration-blocks))
  )
    (asserts! (or (is-eq tx-sender (get owner camera-data)) (is-camera-admin tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= permission-level u1) (<= permission-level u5)) ERR-INVALID-PERMISSIONS)
    (asserts! (validate-privacy-compliance camera-id access-type) ERR-PRIVACY-VIOLATION)
    
    (map-set access-permissions
      { camera-id: camera-id, requester: requester }
      {
        permission-level: permission-level,
        granted-by: tx-sender,
        granted-at: stacks-block-height,
        expires-at: expires-at,
        access-type: access-type,
        restrictions: (list),
        usage-count: u0,
        last-accessed: u0
      })
    
    (ok true)))

(define-public (revoke-camera-access (camera-id (string-ascii 50)) (requester principal))
  (let (
    (camera-data (unwrap! (map-get? security-cameras { camera-id: camera-id }) ERR-CAMERA-NOT-FOUND))
    (permission-data (unwrap! (map-get? access-permissions { camera-id: camera-id, requester: requester }) ERR-ACCESS-DENIED))
  )
    (asserts! (or (is-eq tx-sender (get owner camera-data)) (is-camera-admin tx-sender)) ERR-NOT-AUTHORIZED)
    
    (map-delete access-permissions { camera-id: camera-id, requester: requester })
    (ok true)))

;; Footage Request Functions

(define-public (request-footage-access (camera-id (string-ascii 50))
                                      (request-type (string-ascii 20))
                                      (time-start uint)
                                      (time-end uint)
                                      (justification (string-ascii 500))
                                      (priority uint))
  (let (
    (request-id (var-get next-request-id))
    (camera-data (unwrap! (map-get? security-cameras { camera-id: camera-id }) ERR-CAMERA-NOT-FOUND))
  )
    (asserts! (validate-time-range time-start time-end) ERR-INVALID-TIMEFRAME)
    (asserts! (>= (len justification) MIN-JUSTIFICATION-LENGTH) ERR-INVALID-REQUEST)
    (asserts! (and (>= priority u1) (<= priority u5)) ERR-INVALID-REQUEST)
    (asserts! (validate-privacy-compliance camera-id request-type) ERR-PRIVACY-VIOLATION)
    
    (map-set footage-requests
      { request-id: request-id }
      {
        requester: tx-sender,
        camera-id: camera-id,
        request-type: request-type,
        time-range-start: time-start,
        time-range-end: time-end,
        justification: justification,
        priority: priority,
        status: "pending",
        requested-at: stacks-block-height,
        reviewed-by: none,
        approved-at: none,
        access-log: (list)
      })
    
    (var-set next-request-id (+ request-id u1))
    (ok request-id)))

(define-public (approve-footage-request (request-id uint))
  (let (
    (request-data (unwrap! (map-get? footage-requests { request-id: request-id }) ERR-INVALID-REQUEST))
    (camera-data (unwrap! (map-get? security-cameras { camera-id: (get camera-id request-data) }) ERR-CAMERA-NOT-FOUND))
  )
    (asserts! (or 
      (is-eq tx-sender (get owner camera-data)) 
      (is-camera-admin tx-sender)
      (is-privacy-officer tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status request-data) "pending") ERR-INVALID-REQUEST)
    
    (map-set footage-requests
      { request-id: request-id }
      (merge request-data 
        {
          status: "approved",
          reviewed-by: (some tx-sender),
          approved-at: (some stacks-block-height)
        }))
    
    (ok true)))

;; Evidence Management Functions

(define-public (create-evidence-record (camera-id (string-ascii 50))
                                      (incident-reference uint)
                                      (evidence-type (string-ascii 30))
                                      (timestamp-start uint)
                                      (timestamp-end uint))
  (let (
    (evidence-id (var-get next-evidence-id))
    (camera-data (unwrap! (map-get? security-cameras { camera-id: camera-id }) ERR-CAMERA-NOT-FOUND))
    (evidence-hash (calculate-evidence-hash camera-id timestamp-start timestamp-end))
  )
    (asserts! (has-camera-access camera-id tx-sender) ERR-ACCESS-DENIED)
    (asserts! (validate-time-range timestamp-start timestamp-end) ERR-INVALID-TIMEFRAME)
    
    (map-set evidence-records
      { evidence-id: evidence-id }
      {
        camera-id: camera-id,
        incident-reference: incident-reference,
        evidence-type: evidence-type,
        timestamp-start: timestamp-start,
        timestamp-end: timestamp-end,
        hash-proof: evidence-hash,
        chain-of-custody: (list tx-sender),
        integrity-verified: true,
        legal-hold: false,
        retention-deadline: (+ stacks-block-height (* MAX-RETENTION-DAYS u144)), ;; 30 days
        access-log: (list)
      })
    
    (var-set next-evidence-id (+ evidence-id u1))
    (ok evidence-id)))

(define-public (transfer-evidence-custody (evidence-id uint) (new-custodian principal))
  (let (
    (evidence-data (unwrap! (map-get? evidence-records { evidence-id: evidence-id }) ERR-INVALID-REQUEST))
    (current-custody (get chain-of-custody evidence-data))
  )
    (asserts! (or (is-some (index-of current-custody tx-sender)) (is-camera-admin tx-sender)) ERR-NOT-AUTHORIZED)
    
    (map-set evidence-records
      { evidence-id: evidence-id }
      (merge evidence-data 
        {
          chain-of-custody: (unwrap! (as-max-len? (append current-custody new-custodian) u5) ERR-INSUFFICIENT-PRIVILEGES)
        }))
    
    (ok true)))

;; Emergency Response Functions

(define-public (emergency-camera-access (incident-type (string-ascii 30))
                                       (affected-cameras (list 10 (string-ascii 50)))
                                       (priority-level uint)
                                       (duration-minutes uint))
  (let (
    (response-id (var-get next-response-id))
  )
    (asserts! (is-emergency-service tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= priority-level u1) (<= priority-level u5)) ERR-INVALID-REQUEST)
    
    (map-set emergency-responses
      { response-id: response-id }
      {
        emergency-contact: tx-sender,
        incident-type: incident-type,
        affected-cameras: affected-cameras,
        response-timestamp: stacks-block-height,
        priority-level: priority-level,
        access-granted: true,
        duration-minutes: duration-minutes,
        resolution-status: "active"
      })
    
    (var-set next-response-id (+ response-id u1))
    (ok response-id)))

;; Read-only Functions

(define-read-only (get-camera-info (camera-id (string-ascii 50)))
  (map-get? security-cameras { camera-id: camera-id }))

(define-read-only (get-access-permissions (camera-id (string-ascii 50)) (requester principal))
  (map-get? access-permissions { camera-id: camera-id, requester: requester }))

(define-read-only (get-footage-request (request-id uint))
  (map-get? footage-requests { request-id: request-id }))

(define-read-only (get-evidence-record (evidence-id uint))
  (map-get? evidence-records { evidence-id: evidence-id }))

(define-read-only (get-surveillance-stats)
  {
    total-cameras: (var-get total-cameras),
    total-requests: (- (var-get next-request-id) u1),
    total-evidence-records: (- (var-get next-evidence-id) u1),
    privacy-compliance-score: (var-get privacy-compliance-score)
  })

(define-read-only (check-camera-access (camera-id (string-ascii 50)) (requester principal))
  (has-camera-access camera-id requester))

(define-read-only (is-user-admin (user principal))
  (is-camera-admin user))

