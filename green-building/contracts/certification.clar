;; Green Building Certification Registry
;; A comprehensive system for managing green building certifications

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-level (err u104))
(define-constant err-expired (err u105))
(define-constant err-not-auditor (err u106))
(define-constant err-invalid-status (err u107))
(define-constant err-invalid-input (err u108))

;; Data Variables
(define-data-var cert-id-nonce uint u0)
(define-data-var audit-fee uint u1000000)

;; Certification levels
(define-constant level-bronze u1)
(define-constant level-silver u2)
(define-constant level-gold u3)
(define-constant level-platinum u4)

;; Status codes
(define-constant status-pending u1)
(define-constant status-active u2)
(define-constant status-expired u3)
(define-constant status-revoked u4)

;; Data Maps
(define-map buildings
  { building-id: uint }
  {
    owner: principal,
    name: (string-ascii 100),
    location: (string-ascii 200),
    area-sqft: uint,
    year-built: uint,
    registered-at: uint
  }
)

(define-map certifications
  { cert-id: uint }
  {
    building-id: uint,
    level: uint,
    auditor: principal,
    issue-date: uint,
    expiry-date: uint,
    status: uint,
    energy-score: uint,
    water-score: uint,
    materials-score: uint,
    indoor-quality-score: uint,
    total-score: uint
  }
)

(define-map auditors
  { auditor: principal }
  {
    name: (string-ascii 100),
    license-number: (string-ascii 50),
    approved: bool,
    certifications-issued: uint,
    registered-at: uint
  }
)

(define-map building-owner-map
  { owner: principal, building-id: uint }
  { exists: bool }
)

(define-map auditor-certifications
  { auditor: principal, cert-id: uint }
  { exists: bool }
)

;; Read-only functions
(define-read-only (get-building (building-id uint))
  (map-get? buildings { building-id: building-id })
)

(define-read-only (get-certification (cert-id uint))
  (map-get? certifications { cert-id: cert-id })
)

(define-read-only (get-auditor (auditor principal))
  (map-get? auditors { auditor: auditor })
)

(define-read-only (get-audit-fee)
  (ok (var-get audit-fee))
)

(define-read-only (get-cert-nonce)
  (ok (var-get cert-id-nonce))
)

(define-read-only (is-building-owner (building-id uint) (owner principal))
  (ok (default-to false 
    (get exists (map-get? building-owner-map { owner: owner, building-id: building-id }))
  ))
)

(define-read-only (is-approved-auditor (auditor principal))
  (ok (default-to false 
    (get approved (map-get? auditors { auditor: auditor }))
  ))
)

(define-read-only (get-certification-status (cert-id uint))
  (ok (get status (unwrap! (map-get? certifications { cert-id: cert-id }) err-not-found)))
)

;; Private functions
(define-private (calculate-total-score (energy uint) (water uint) (materials uint) (indoor uint))
  (/ (+ energy water materials indoor) u4)
)

(define-private (determine-level (total-score uint))
  (if (>= total-score u90)
    level-platinum
    (if (>= total-score u75)
      level-gold
      (if (>= total-score u60)
        level-silver
        level-bronze
      )
    )
  )
)

(define-private (validate-string-not-empty (input (string-ascii 100)))
  (> (len input) u0)
)

(define-private (validate-location-not-empty (input (string-ascii 200)))
  (> (len input) u0)
)

(define-private (validate-license-not-empty (input (string-ascii 50)))
  (> (len input) u0)
)

;; Public functions - Building Registration
(define-public (register-building 
  (name (string-ascii 100))
  (location (string-ascii 200))
  (area-sqft uint)
  (year-built uint))
  (let
    (
      (building-id (+ (var-get cert-id-nonce) u1))
      (validated-name name)
      (validated-location location)
    )
    (asserts! (validate-string-not-empty validated-name) err-invalid-input)
    (asserts! (validate-location-not-empty validated-location) err-invalid-input)
    (asserts! (> area-sqft u0) err-invalid-input)
    (asserts! (>= year-built u1900) err-invalid-input)
    (asserts! (<= year-built u2100) err-invalid-input)
    
    (map-set buildings
      { building-id: building-id }
      {
        owner: tx-sender,
        name: validated-name,
        location: validated-location,
        area-sqft: area-sqft,
        year-built: year-built,
        registered-at: block-height
      }
    )
    
    (map-set building-owner-map
      { owner: tx-sender, building-id: building-id }
      { exists: true }
    )
    
    (var-set cert-id-nonce building-id)
    (ok building-id)
  )
)

;; Auditor Management
(define-public (register-auditor 
  (name (string-ascii 100))
  (license-number (string-ascii 50)))
  (let
    (
      (validated-name name)
      (validated-license license-number)
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? auditors { auditor: tx-sender })) err-already-exists)
    (asserts! (validate-string-not-empty validated-name) err-invalid-input)
    (asserts! (validate-license-not-empty validated-license) err-invalid-input)
    
    (map-set auditors
      { auditor: tx-sender }
      {
        name: validated-name,
        license-number: validated-license,
        approved: true,
        certifications-issued: u0,
        registered-at: block-height
      }
    )
    (ok true)
  )
)

(define-public (approve-auditor (auditor principal))
  (let
    (
      (validated-auditor auditor)
      (auditor-data (unwrap! (map-get? auditors { auditor: validated-auditor }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (is-eq validated-auditor contract-owner)) err-invalid-input)
    
    (map-set auditors
      { auditor: validated-auditor }
      (merge auditor-data { approved: true })
    )
    (ok true)
  )
)

(define-public (revoke-auditor (auditor principal))
  (let
    (
      (validated-auditor auditor)
      (auditor-data (unwrap! (map-get? auditors { auditor: validated-auditor }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (is-eq validated-auditor contract-owner)) err-invalid-input)
    
    (map-set auditors
      { auditor: validated-auditor }
      (merge auditor-data { approved: false })
    )
    (ok true)
  )
)

;; Certification Issuance
(define-public (issue-certification
  (building-id uint)
  (energy-score uint)
  (water-score uint)
  (materials-score uint)
  (indoor-quality-score uint)
  (validity-blocks uint))
  (let
    (
      (cert-id (+ (var-get cert-id-nonce) u1))
      (validated-building-id building-id)
      (validated-energy energy-score)
      (validated-water water-score)
      (validated-materials materials-score)
      (validated-indoor indoor-quality-score)
      (validated-validity validity-blocks)
      (building (unwrap! (map-get? buildings { building-id: validated-building-id }) err-not-found))
      (auditor-data (unwrap! (map-get? auditors { auditor: tx-sender }) err-not-auditor))
      (total-score (calculate-total-score validated-energy validated-water validated-materials validated-indoor))
      (cert-level (determine-level total-score))
      (expiry-block (+ block-height validated-validity))
    )
    (asserts! (get approved auditor-data) err-unauthorized)
    (asserts! (<= validated-energy u100) err-invalid-input)
    (asserts! (<= validated-water u100) err-invalid-input)
    (asserts! (<= validated-materials u100) err-invalid-input)
    (asserts! (<= validated-indoor u100) err-invalid-input)
    (asserts! (> validated-validity u0) err-invalid-input)
    (asserts! (< validated-validity u1000000) err-invalid-input)
    
    (map-set certifications
      { cert-id: cert-id }
      {
        building-id: validated-building-id,
        level: cert-level,
        auditor: tx-sender,
        issue-date: block-height,
        expiry-date: expiry-block,
        status: status-active,
        energy-score: validated-energy,
        water-score: validated-water,
        materials-score: validated-materials,
        indoor-quality-score: validated-indoor,
        total-score: total-score
      }
    )
    
    (map-set auditor-certifications
      { auditor: tx-sender, cert-id: cert-id }
      { exists: true }
    )
    
    (map-set auditors
      { auditor: tx-sender }
      (merge auditor-data { certifications-issued: (+ (get certifications-issued auditor-data) u1) })
    )
    
    (var-set cert-id-nonce cert-id)
    (ok cert-id)
  )
)

;; Certification Management
(define-public (revoke-certification (cert-id uint))
  (let
    (
      (validated-cert-id cert-id)
      (cert (unwrap! (map-get? certifications { cert-id: validated-cert-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status cert) status-active) err-invalid-status)
    (asserts! (> validated-cert-id u0) err-invalid-input)
    
    (map-set certifications
      { cert-id: validated-cert-id }
      (merge cert { status: status-revoked })
    )
    (ok true)
  )
)

(define-public (renew-certification (cert-id uint) (validity-blocks uint))
  (let
    (
      (validated-cert-id cert-id)
      (validated-validity validity-blocks)
      (cert (unwrap! (map-get? certifications { cert-id: validated-cert-id }) err-not-found))
      (auditor-data (unwrap! (map-get? auditors { auditor: tx-sender }) err-not-auditor))
      (new-expiry (+ block-height validated-validity))
    )
    (asserts! (get approved auditor-data) err-unauthorized)
    (asserts! (is-eq (get auditor cert) tx-sender) err-unauthorized)
    (asserts! (> validated-cert-id u0) err-invalid-input)
    (asserts! (> validated-validity u0) err-invalid-input)
    (asserts! (< validated-validity u1000000) err-invalid-input)
    
    (map-set certifications
      { cert-id: validated-cert-id }
      (merge cert { 
        expiry-date: new-expiry,
        status: status-active 
      })
    )
    (ok true)
  )
)

;; Administrative functions
(define-public (set-audit-fee (new-fee uint))
  (let
    (
      (validated-fee new-fee)
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (>= validated-fee u0) err-invalid-input)
    (asserts! (<= validated-fee u100000000) err-invalid-input)
    (var-set audit-fee validated-fee)
    (ok true)
  )
)

(define-public (transfer-building-ownership (building-id uint) (new-owner principal))
  (let
    (
      (validated-building-id building-id)
      (validated-new-owner new-owner)
      (building (unwrap! (map-get? buildings { building-id: validated-building-id }) err-not-found))
    )
    (asserts! (is-eq (get owner building) tx-sender) err-unauthorized)
    (asserts! (not (is-eq validated-new-owner tx-sender)) err-invalid-input)
    (asserts! (> validated-building-id u0) err-invalid-input)
    
    (map-delete building-owner-map { owner: tx-sender, building-id: validated-building-id })
    
    (map-set buildings
      { building-id: validated-building-id }
      (merge building { owner: validated-new-owner })
    )
    
    (map-set building-owner-map
      { owner: validated-new-owner, building-id: validated-building-id }
      { exists: true }
    )
    (ok true)
  )
)