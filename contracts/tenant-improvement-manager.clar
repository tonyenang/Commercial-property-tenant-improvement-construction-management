;; title: tenant-improvement-manager
;; version: 1.0.0
;; summary: Manage construction schedules, coordinate contractors, track budgets, conduct inspections, and facilitate tenant move-in
;; description: A comprehensive platform for coordinating tenant improvement construction projects with transparent tracking of timelines, budgets, contractors, and inspections

;;Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-insufficient-budget (err u104))
(define-constant err-already-exists (err u105))
(define-constant err-invalid-input (err u106))

;; Project status constants
(define-constant status-planning u1)
(define-constant status-in-progress u2)
(define-constant status-inspection u3)
(define-constant status-punch-list u4)
(define-constant status-completed u5)

;; Data Variables
(define-data-var project-nonce uint u0)
(define-data-var contractor-nonce uint u0)
(define-data-var inspection-nonce uint u0)
(define-data-var schedule-nonce uint u0)

;; Data Maps

;; Projects: Core project information
(define-map projects
  uint
  {
    property-address: (string-ascii 100),
    tenant-name: (string-ascii 50),
    scope: (string-ascii 200),
    manager: principal,
    status: uint,
    start-block: uint,
    target-completion: uint,
    actual-completion: (optional uint),
    total-budget: uint,
    spent-budget: uint,
    created-at: uint
  }
)

;; Contractors: Registered contractors
(define-map contractors
  uint
  {
    name: (string-ascii 50),
    license-number: (string-ascii 30),
    specialty: (string-ascii 50),
    contact: (string-ascii 100),
    rating: uint,
    active: bool,
    registered-by: principal
  }
)

;; Contractor Assignments: Links contractors to projects
(define-map contractor-assignments
  { project-id: uint, contractor-id: uint }
  {
    task-description: (string-ascii 200),
    budget-allocated: uint,
    assigned-at: uint,
    completed: bool
  }
)

;; Schedules: Project timeline milestones
(define-map schedules
  uint
  {
    project-id: uint,
    milestone-name: (string-ascii 100),
    target-block: uint,
    actual-block: (optional uint),
    completed: bool,
    notes: (string-ascii 200)
  }
)

;; Inspections: Inspection records
(define-map inspections
  uint
  {
    project-id: uint,
    inspector: principal,
    inspection-type: (string-ascii 50),
    inspection-block: uint,
    passed: bool,
    findings: (string-ascii 300),
    remediation-required: bool,
    remediation-completed: bool
  }
)

;; Budget Line Items: Detailed budget tracking
(define-map budget-items
  { project-id: uint, item-id: uint }
  {
    description: (string-ascii 100),
    allocated-amount: uint,
    spent-amount: uint,
    category: (string-ascii 30)
  }
)

;; Move-In Tracking: Tenant move-in coordination
(define-map move-in-records
  uint
  {
    scheduled-block: uint,
    actual-block: (optional uint),
    punch-list-items: uint,
    punch-list-completed: uint,
    tenant-accepted: bool,
    acceptance-notes: (string-ascii 200)
  }
)

;; Public Functions

;; Create a new tenant improvement project
(define-public (create-project
  (property-address (string-ascii 100))
  (tenant-name (string-ascii 50))
  (scope (string-ascii 200))
  (target-completion uint)
  (total-budget uint))
  (let
    (
      (project-id (+ (var-get project-nonce) u1))
    )
    (asserts! (> (len property-address) u0) err-invalid-input)
    (asserts! (> (len tenant-name) u0) err-invalid-input)
    (asserts! (> total-budget u0) err-invalid-input)
    (asserts! (> target-completion block-height) err-invalid-input)
    
    (map-set projects project-id {
      property-address: property-address,
      tenant-name: tenant-name,
      scope: scope,
      manager: tx-sender,
      status: status-planning,
      start-block: block-height,
      target-completion: target-completion,
      actual-completion: none,
      total-budget: total-budget,
      spent-budget: u0,
      created-at: block-height
    })
    
    (var-set project-nonce project-id)
    (ok project-id)
  )
)

;; Update project status
(define-public (update-project-status (project-id uint) (new-status uint))
  (let
    (
      (project (unwrap! (map-get? projects project-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get manager project)) err-unauthorized)
    (asserts! (and (>= new-status status-planning) (<= new-status status-completed)) err-invalid-status)
    
    (map-set projects project-id
      (merge project { status: new-status })
    )
    (ok true)
  )
)

;; Register a new contractor
(define-public (register-contractor
  (name (string-ascii 50))
  (license-number (string-ascii 30))
  (specialty (string-ascii 50))
  (contact (string-ascii 100)))
  (let
    (
      (contractor-id (+ (var-get contractor-nonce) u1))
    )
    (asserts! (> (len name) u0) err-invalid-input)
    (asserts! (> (len license-number) u0) err-invalid-input)
    
    (map-set contractors contractor-id {
      name: name,
      license-number: license-number,
      specialty: specialty,
      contact: contact,
      rating: u5,
      active: true,
      registered-by: tx-sender
    })
    
    (var-set contractor-nonce contractor-id)
    (ok contractor-id)
  )
)

;; Assign contractor to project
(define-public (assign-contractor
  (project-id uint)
  (contractor-id uint)
  (task-description (string-ascii 200))
  (budget-allocated uint))
  (let
    (
      (project (unwrap! (map-get? projects project-id) err-not-found))
      (contractor (unwrap! (map-get? contractors contractor-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get manager project)) err-unauthorized)
    (asserts! (get active contractor) err-invalid-status)
    (asserts! (<= (+ (get spent-budget project) budget-allocated) (get total-budget project)) err-insufficient-budget)
    
    (map-set contractor-assignments
      { project-id: project-id, contractor-id: contractor-id }
      {
        task-description: task-description,
        budget-allocated: budget-allocated,
        assigned-at: block-height,
        completed: false
      }
    )
    (ok true)
  )
)

;; Create schedule milestone
(define-public (create-milestone
  (project-id uint)
  (milestone-name (string-ascii 100))
  (target-block uint)
  (notes (string-ascii 200)))
  (let
    (
      (project (unwrap! (map-get? projects project-id) err-not-found))
      (schedule-id (+ (var-get schedule-nonce) u1))
    )
    (asserts! (is-eq tx-sender (get manager project)) err-unauthorized)
    (asserts! (> target-block block-height) err-invalid-input)
    
    (map-set schedules schedule-id {
      project-id: project-id,
      milestone-name: milestone-name,
      target-block: target-block,
      actual-block: none,
      completed: false,
      notes: notes
    })
    
    (var-set schedule-nonce schedule-id)
    (ok schedule-id)
  )
)

;; Complete milestone
(define-public (complete-milestone (schedule-id uint))
  (let
    (
      (schedule (unwrap! (map-get? schedules schedule-id) err-not-found))
      (project (unwrap! (map-get? projects (get project-id schedule)) err-not-found))
    )
    (asserts! (is-eq tx-sender (get manager project)) err-unauthorized)
    (asserts! (not (get completed schedule)) err-invalid-status)
    
    (map-set schedules schedule-id
      (merge schedule {
        actual-block: (some block-height),
        completed: true
      })
    )
    (ok true)
  )
)

;; Record inspection
(define-public (record-inspection
  (project-id uint)
  (inspection-type (string-ascii 50))
  (passed bool)
  (findings (string-ascii 300))
  (remediation-required bool))
  (let
    (
      (project (unwrap! (map-get? projects project-id) err-not-found))
      (inspection-id (+ (var-get inspection-nonce) u1))
    )
    (asserts! (> (len inspection-type) u0) err-invalid-input)
    
    (map-set inspections inspection-id {
      project-id: project-id,
      inspector: tx-sender,
      inspection-type: inspection-type,
      inspection-block: block-height,
      passed: passed,
      findings: findings,
      remediation-required: remediation-required,
      remediation-completed: false
    })
    
    (var-set inspection-nonce inspection-id)
    (ok inspection-id)
  )
)

;; Complete remediation
(define-public (complete-remediation (inspection-id uint))
  (let
    (
      (inspection (unwrap! (map-get? inspections inspection-id) err-not-found))
      (project (unwrap! (map-get? projects (get project-id inspection)) err-not-found))
    )
    (asserts! (is-eq tx-sender (get manager project)) err-unauthorized)
    (asserts! (get remediation-required inspection) err-invalid-status)
    
    (map-set inspections inspection-id
      (merge inspection { remediation-completed: true })
    )
    (ok true)
  )
)

;; Record expenditure
(define-public (record-expenditure (project-id uint) (amount uint) (description (string-ascii 100)))
  (let
    (
      (project (unwrap! (map-get? projects project-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get manager project)) err-unauthorized)
    (asserts! (<= (+ (get spent-budget project) amount) (get total-budget project)) err-insufficient-budget)
    
    (map-set projects project-id
      (merge project {
        spent-budget: (+ (get spent-budget project) amount)
      })
    )
    (ok true)
  )
)

;; Schedule move-in
(define-public (schedule-move-in (project-id uint) (scheduled-block uint) (punch-list-items uint))
  (let
    (
      (project (unwrap! (map-get? projects project-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get manager project)) err-unauthorized)
    (asserts! (> scheduled-block block-height) err-invalid-input)
    
    (map-set move-in-records project-id {
      scheduled-block: scheduled-block,
      actual-block: none,
      punch-list-items: punch-list-items,
      punch-list-completed: u0,
      tenant-accepted: false,
      acceptance-notes: ""
    })
    (ok true)
  )
)

;; Complete punch list item
(define-public (complete-punch-item (project-id uint))
  (let
    (
      (project (unwrap! (map-get? projects project-id) err-not-found))
      (move-in (unwrap! (map-get? move-in-records project-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get manager project)) err-unauthorized)
    (asserts! (< (get punch-list-completed move-in) (get punch-list-items move-in)) err-invalid-status)
    
    (map-set move-in-records project-id
      (merge move-in {
        punch-list-completed: (+ (get punch-list-completed move-in) u1)
      })
    )
    (ok true)
  )
)

;; Tenant acceptance
(define-public (tenant-accept (project-id uint) (acceptance-notes (string-ascii 200)))
  (let
    (
      (project (unwrap! (map-get? projects project-id) err-not-found))
      (move-in (unwrap! (map-get? move-in-records project-id) err-not-found))
    )
    (asserts! (is-eq (get punch-list-completed move-in) (get punch-list-items move-in)) err-invalid-status)
    
    (map-set move-in-records project-id
      (merge move-in {
        actual-block: (some block-height),
        tenant-accepted: true,
        acceptance-notes: acceptance-notes
      })
    )
    
    (map-set projects project-id
      (merge project {
        status: status-completed,
        actual-completion: (some block-height)
      })
    )
    (ok true)
  )
)

;; Read-Only Functions

;; Get project details
(define-read-only (get-project (project-id uint))
  (ok (map-get? projects project-id))
)

;; Get contractor details
(define-read-only (get-contractor (contractor-id uint))
  (ok (map-get? contractors contractor-id))
)

;; Get contractor assignment
(define-read-only (get-assignment (project-id uint) (contractor-id uint))
  (ok (map-get? contractor-assignments { project-id: project-id, contractor-id: contractor-id }))
)

;; Get schedule milestone
(define-read-only (get-milestone (schedule-id uint))
  (ok (map-get? schedules schedule-id))
)

;; Get inspection record
(define-read-only (get-inspection (inspection-id uint))
  (ok (map-get? inspections inspection-id))
)

;; Get move-in record
(define-read-only (get-move-in (project-id uint))
  (ok (map-get? move-in-records project-id))
)

;; Get project budget status
(define-read-only (get-budget-status (project-id uint))
  (match (map-get? projects project-id)
    project (ok {
      total: (get total-budget project),
      spent: (get spent-budget project),
      remaining: (- (get total-budget project) (get spent-budget project))
    })
    err-not-found
  )
)

;; Get current nonces
(define-read-only (get-nonces)
  (ok {
    projects: (var-get project-nonce),
    contractors: (var-get contractor-nonce),
    inspections: (var-get inspection-nonce),
    schedules: (var-get schedule-nonce)
  })
)
