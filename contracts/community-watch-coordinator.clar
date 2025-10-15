;; Community Watch Coordinator Smart Contract
;; Coordinates neighborhood watch volunteers, manages security patrol schedules,
;; tracks incident reports, facilitates community communication, and ensures neighborhood safety coverage

;; Constants
(define-constant ERR-NOT-AUTHORIZED (err u1))
(define-constant ERR-VOLUNTEER-NOT-FOUND (err u2))
(define-constant ERR-PATROL-NOT-FOUND (err u3))
(define-constant ERR-INCIDENT-NOT-FOUND (err u4))
(define-constant ERR-INVALID-STATUS (err u5))
(define-constant ERR-ALREADY-EXISTS (err u6))
(define-constant ERR-INVALID-TIME (err u7))
(define-constant ERR-INSUFFICIENT-PRIVILEGES (err u8))

(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-VOLUNTEERS u100)
(define-constant MAX-PATROLS u50)
(define-constant MIN-PATROL-DURATION u60) ;; 1 hour in minutes

;; Data Maps and Variables

;; Volunteer management
(define-map volunteers 
  { volunteer-id: principal }
  {
    name: (string-ascii 50),
    contact-info: (string-ascii 100),
    skills: (list 5 (string-ascii 20)),
    availability-hours: (list 7 uint), ;; hours available each day of week
    reputation-score: uint,
    active-status: bool,
    joined-at: uint,
    total-patrols: uint,
    successful-responses: uint
  })

;; Patrol scheduling and management
(define-map patrol-schedules
  { patrol-id: uint }
  {
    coordinator: principal,
    assigned-volunteers: (list 5 principal),
    area-coverage: (string-ascii 100),
    start-time: uint,
    end-time: uint,
    patrol-type: (string-ascii 20), ;; walking, driving, stationary
    status: (string-ascii 20), ;; scheduled, active, completed, cancelled
    priority-level: uint, ;; 1-5 scale
    equipment-needed: (list 3 (string-ascii 30)),
    notes: (string-ascii 200)
  })

;; Incident reporting and tracking
(define-map incident-reports
  { incident-id: uint }
  {
    reporter: principal,
    location: (string-ascii 100),
    incident-type: (string-ascii 30),
    description: (string-ascii 500),
    severity: uint, ;; 1-5 scale
    timestamp: uint,
    status: (string-ascii 20), ;; reported, investigating, resolved, false-alarm
    assigned-volunteers: (list 3 principal),
    resolution-notes: (string-ascii 300),
    follow-up-required: bool
  })

;; Community governance
(define-map governance-proposals
  { proposal-id: uint }
  {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    proposal-type: (string-ascii 30),
    votes-for: uint,
    votes-against: uint,
    voting-deadline: uint,
    status: (string-ascii 20), ;; active, passed, rejected, expired
    implementation-notes: (string-ascii 200)
  })

;; Communication channels
(define-map community-messages
  { message-id: uint }
  {
    sender: principal,
    message-type: (string-ascii 20), ;; alert, update, announcement
    content: (string-ascii 300),
    priority: uint,
    timestamp: uint,
    area-scope: (string-ascii 50),
    read-by: (list 20 principal)
  })

;; Counter variables
(define-data-var next-patrol-id uint u1)
(define-data-var next-incident-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var next-message-id uint u1)
(define-data-var total-volunteers uint u0)
(define-data-var community-safety-score uint u75) ;; out of 100

;; Authorization lists
(define-data-var coordinators (list 10 principal) (list CONTRACT-OWNER))
(define-data-var emergency-contacts (list 5 principal) (list))

;; Private Functions

(define-private (is-coordinator (user principal))
  (is-some (index-of (var-get coordinators) user)))

(define-private (is-volunteer-registered (volunteer principal))
  (is-some (map-get? volunteers { volunteer-id: volunteer })))

(define-private (calculate-reputation-score (volunteer principal))
  (let (
    (volunteer-data (unwrap! (map-get? volunteers { volunteer-id: volunteer }) u0))
    (total-patrols (get total-patrols volunteer-data))
    (successful-responses (get successful-responses volunteer-data))
  )
    (if (> total-patrols u0)
      (/ (* successful-responses u100) total-patrols)
      u50))) ;; default score for new volunteers

(define-private (update-community-safety-score)
  (let (
    (total-incidents (var-get next-incident-id))
    (resolved-incidents u0) ;; Simplified - would count resolved incidents in real implementation
    (calculated-score (if (> total-incidents u0) (+ u50 (/ (* resolved-incidents u50) total-incidents)) u75))
  )
    (if (> total-incidents u0)
      (var-set community-safety-score 
        (if (> calculated-score u100) u100 calculated-score))
      (var-set community-safety-score u75))))

(define-private (count-resolved-incidents (item uint) (acc uint))
  acc) ;; Simplified for this implementation

(define-private (validate-time-range (start uint) (end uint))
  (and (> end start) (>= (- end start) MIN-PATROL-DURATION)))

;; Public Functions

;; Volunteer Management Functions

(define-public (register-volunteer (name (string-ascii 50)) 
                                  (contact-info (string-ascii 100))
                                  (skills (list 5 (string-ascii 20)))
                                  (availability (list 7 uint)))
  (let (
    (volunteer-id tx-sender)
  )
    (asserts! (< (var-get total-volunteers) MAX-VOLUNTEERS) ERR-INSUFFICIENT-PRIVILEGES)
    (asserts! (is-none (map-get? volunteers { volunteer-id: volunteer-id })) ERR-ALREADY-EXISTS)
    
    (map-set volunteers
      { volunteer-id: volunteer-id }
      {
        name: name,
        contact-info: contact-info,
        skills: skills,
        availability-hours: availability,
        reputation-score: u50, ;; starting reputation
        active-status: true,
        joined-at: stacks-block-height,
        total-patrols: u0,
        successful-responses: u0
      })
    
    (var-set total-volunteers (+ (var-get total-volunteers) u1))
    (ok volunteer-id)))

(define-public (update-volunteer-status (volunteer principal) (active bool))
  (let (
    (volunteer-data (unwrap! (map-get? volunteers { volunteer-id: volunteer }) ERR-VOLUNTEER-NOT-FOUND))
  )
    (asserts! (or (is-eq tx-sender volunteer) (is-coordinator tx-sender)) ERR-NOT-AUTHORIZED)
    
    (map-set volunteers
      { volunteer-id: volunteer }
      (merge volunteer-data { active-status: active }))
    
    (ok true)))

;; Patrol Management Functions

(define-public (create-patrol-schedule (area-coverage (string-ascii 100))
                                      (start-time uint)
                                      (end-time uint)
                                      (patrol-type (string-ascii 20))
                                      (priority uint)
                                      (equipment (list 3 (string-ascii 30)))
                                      (notes (string-ascii 200)))
  (let (
    (patrol-id (var-get next-patrol-id))
  )
    (asserts! (is-coordinator tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (validate-time-range start-time end-time) ERR-INVALID-TIME)
    (asserts! (and (>= priority u1) (<= priority u5)) ERR-INVALID-STATUS)
    
    (map-set patrol-schedules
      { patrol-id: patrol-id }
      {
        coordinator: tx-sender,
        assigned-volunteers: (list),
        area-coverage: area-coverage,
        start-time: start-time,
        end-time: end-time,
        patrol-type: patrol-type,
        status: "scheduled",
        priority-level: priority,
        equipment-needed: equipment,
        notes: notes
      })
    
    (var-set next-patrol-id (+ patrol-id u1))
    (ok patrol-id)))

(define-public (assign-volunteer-to-patrol (patrol-id uint) (volunteer principal))
  (let (
    (patrol-data (unwrap! (map-get? patrol-schedules { patrol-id: patrol-id }) ERR-PATROL-NOT-FOUND))
    (volunteer-data (unwrap! (map-get? volunteers { volunteer-id: volunteer }) ERR-VOLUNTEER-NOT-FOUND))
    (current-volunteers (get assigned-volunteers patrol-data))
  )
    (asserts! (is-coordinator tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get active-status volunteer-data) ERR-INVALID-STATUS)
    (asserts! (< (len current-volunteers) u5) ERR-INSUFFICIENT-PRIVILEGES)
    
    (map-set patrol-schedules
      { patrol-id: patrol-id }
      (merge patrol-data 
        { assigned-volunteers: (unwrap! (as-max-len? (append current-volunteers volunteer) u5) ERR-INSUFFICIENT-PRIVILEGES) }))
    
    (ok true)))

(define-public (update-patrol-status (patrol-id uint) (new-status (string-ascii 20)))
  (let (
    (patrol-data (unwrap! (map-get? patrol-schedules { patrol-id: patrol-id }) ERR-PATROL-NOT-FOUND))
  )
    (asserts! (or (is-eq tx-sender (get coordinator patrol-data)) (is-coordinator tx-sender)) ERR-NOT-AUTHORIZED)
    
    (map-set patrol-schedules
      { patrol-id: patrol-id }
      (merge patrol-data { status: new-status }))
    
    ;; Update volunteer patrol counts if completed
    (if (is-eq new-status "completed")
      (map update-volunteer-patrol-count (get assigned-volunteers patrol-data))
      (list))
    
    (ok true)))

;; Incident Management Functions

(define-public (report-incident (location (string-ascii 100))
                               (incident-type (string-ascii 30))
                               (description (string-ascii 500))
                               (severity uint))
  (let (
    (incident-id (var-get next-incident-id))
  )
    (asserts! (and (>= severity u1) (<= severity u5)) ERR-INVALID-STATUS)
    
    (map-set incident-reports
      { incident-id: incident-id }
      {
        reporter: tx-sender,
        location: location,
        incident-type: incident-type,
        description: description,
        severity: severity,
        timestamp: stacks-block-height,
        status: "reported",
        assigned-volunteers: (list),
        resolution-notes: "",
        follow-up-required: (>= severity u3)
      })
    
    (var-set next-incident-id (+ incident-id u1))
    (ok incident-id)))

(define-public (assign-incident-response (incident-id uint) (volunteer-list (list 3 principal)))
  (let (
    (incident-data (unwrap! (map-get? incident-reports { incident-id: incident-id }) ERR-INCIDENT-NOT-FOUND))
  )
    (asserts! (is-coordinator tx-sender) ERR-NOT-AUTHORIZED)
    
    (map-set incident-reports
      { incident-id: incident-id }
      (merge incident-data 
        { 
          assigned-volunteers: volunteer-list,
          status: "investigating"
        }))
    
    (ok true)))

;; Communication Functions

(define-public (broadcast-message (message-type (string-ascii 20))
                                 (content (string-ascii 300))
                                 (priority uint)
                                 (area-scope (string-ascii 50)))
  (let (
    (message-id (var-get next-message-id))
  )
    (asserts! (or (is-volunteer-registered tx-sender) (is-coordinator tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= priority u1) (<= priority u5)) ERR-INVALID-STATUS)
    
    (map-set community-messages
      { message-id: message-id }
      {
        sender: tx-sender,
        message-type: message-type,
        content: content,
        priority: priority,
        timestamp: stacks-block-height,
        area-scope: area-scope,
        read-by: (list)
      })
    
    (var-set next-message-id (+ message-id u1))
    (ok message-id)))

;; Governance Functions

(define-public (create-governance-proposal (title (string-ascii 100))
                                          (description (string-ascii 500))
                                          (proposal-type (string-ascii 30))
                                          (voting-deadline uint))
  (let (
    (proposal-id (var-get next-proposal-id))
  )
    (asserts! (is-volunteer-registered tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> voting-deadline stacks-block-height) ERR-INVALID-TIME)
    
    (map-set governance-proposals
      { proposal-id: proposal-id }
      {
        proposer: tx-sender,
        title: title,
        description: description,
        proposal-type: proposal-type,
        votes-for: u0,
        votes-against: u0,
        voting-deadline: voting-deadline,
        status: "active",
        implementation-notes: ""
      })
    
    (var-set next-proposal-id (+ proposal-id u1))
    (ok proposal-id)))

;; Read-only Functions

(define-read-only (get-volunteer-info (volunteer principal))
  (map-get? volunteers { volunteer-id: volunteer }))

(define-read-only (get-patrol-details (patrol-id uint))
  (map-get? patrol-schedules { patrol-id: patrol-id }))

(define-read-only (get-incident-details (incident-id uint))
  (map-get? incident-reports { incident-id: incident-id }))

(define-read-only (get-community-stats)
  {
    total-volunteers: (var-get total-volunteers),
    total-patrols: (- (var-get next-patrol-id) u1),
    total-incidents: (- (var-get next-incident-id) u1),
    safety-score: (var-get community-safety-score)
  })

(define-read-only (is-user-coordinator (user principal))
  (is-coordinator user))

;; Helper function for updating volunteer patrol counts
(define-private (update-volunteer-patrol-count (volunteer principal))
  (match (map-get? volunteers { volunteer-id: volunteer })
    volunteer-data 
      (map-set volunteers
        { volunteer-id: volunteer }
        (merge volunteer-data 
          { 
            total-patrols: (+ (get total-patrols volunteer-data) u1),
            reputation-score: (calculate-reputation-score volunteer)
          }))
    false))

