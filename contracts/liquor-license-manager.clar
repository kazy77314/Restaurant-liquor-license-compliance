
;; Liquor License Manager
;; Manages liquor license renewals, compliance inspections, violation tracking, and enforcement actions

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-not-found (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-license-expired (err u105))
(define-constant err-license-suspended (err u106))
(define-constant err-invalid-status (err u107))

;; Data Variables
(define-data-var license-counter uint u0)
(define-data-var inspection-counter uint u0)
(define-data-var violation-counter uint u0)
(define-data-var enforcement-counter uint u0)
(define-data-var citation-counter uint u0)

;; Data Maps

;; License Registry
(define-map licenses
    { license-id: uint }
    {
        establishment-id: principal,
        establishment-name: (string-ascii 200),
        business-address: (string-ascii 300),
        owner-name: (string-ascii 200),
        license-type: (string-ascii 50),
        license-class: (string-ascii 50),
        issue-date: uint,
        expiration-date: uint,
        last-renewal-date: uint,
        status: (string-ascii 30),
        is-active: bool,
        compliance-score: uint,
        total-violations: uint,
        risk-rating: (string-ascii 20),
        seating-capacity: uint,
        created-at: uint
    }
)

;; Establishment License Lookup
(define-map establishment-licenses
    { establishment-id: principal }
    { license-id: uint }
)

;; Compliance Inspections
(define-map inspections
    { inspection-id: uint }
    {
        license-id: uint,
        inspector-id: principal,
        inspection-date: uint,
        inspection-type: (string-ascii 50),
        scheduled-date: uint,
        completed: bool,
        passed: bool,
        findings: (string-ascii 500),
        violations-found: uint,
        follow-up-required: bool,
        follow-up-date: (optional uint),
        notes: (string-ascii 500)
    }
)

;; Violations
(define-map violations
    { violation-id: uint }
    {
        license-id: uint,
        inspection-id: (optional uint),
        violation-type: (string-ascii 100),
        violation-code: (string-ascii 20),
        severity-level: uint,
        description: (string-ascii 500),
        evidence: (string-ascii 300),
        violation-date: uint,
        reported-by: principal,
        status: (string-ascii 30),
        corrected: bool,
        correction-date: (optional uint),
        correction-evidence: (optional (string-ascii 300))
    }
)

;; Citations
(define-map citations
    { citation-id: uint }
    {
        violation-id: uint,
        license-id: uint,
        citation-number: (string-ascii 50),
        issue-date: uint,
        fine-amount: uint,
        paid: bool,
        payment-date: (optional uint),
        due-date: uint,
        payment-status: (string-ascii 30)
    }
)

;; Enforcement Actions
(define-map enforcement-actions
    { enforcement-id: uint }
    {
        license-id: uint,
        action-type: (string-ascii 50),
        violation-ids: (string-ascii 200),
        effective-date: uint,
        end-date: (optional uint),
        reason: (string-ascii 500),
        issued-by: principal,
        status: (string-ascii 30),
        appeal-filed: bool,
        appeal-outcome: (optional (string-ascii 100))
    }
)

;; Inspectors Registry
(define-map inspectors
    { inspector-id: principal }
    {
        inspector-name: (string-ascii 200),
        badge-number: (string-ascii 50),
        certification-level: uint,
        territory: (string-ascii 100),
        is-active: bool,
        total-inspections: uint,
        inspections-this-month: uint
    }
)

;; License Renewal History
(define-map renewal-history
    { license-id: uint, renewal-sequence: uint }
    {
        renewal-date: uint,
        previous-expiration: uint,
        new-expiration: uint,
        renewal-fee-paid: uint,
        processed-by: principal,
        notes: (string-ascii 300)
    }
)

;; Compliance Metrics
(define-map compliance-metrics
    { license-id: uint, period: uint }
    {
        inspections-count: uint,
        violations-count: uint,
        citations-count: uint,
        warnings-count: uint,
        compliance-score: uint,
        risk-level: uint,
        last-updated: uint
    }
)

;; Violation Type Configuration
(define-map violation-types
    { violation-code: (string-ascii 20) }
    {
        description: (string-ascii 200),
        base-severity: uint,
        base-fine: uint,
        requires-immediate-action: bool
    }
)

;; Authorization
(define-map authorized-users
    { user: principal }
    { 
        authorized: bool,
        role: (string-ascii 30)
    }
)

;; Read-only functions

(define-read-only (get-license (license-id uint))
    (map-get? licenses { license-id: license-id })
)

(define-read-only (get-establishment-license (establishment-id principal))
    (match (map-get? establishment-licenses { establishment-id: establishment-id })
        license-data (get-license (get license-id license-data))
        none
    )
)

(define-read-only (get-inspection (inspection-id uint))
    (map-get? inspections { inspection-id: inspection-id })
)

(define-read-only (get-violation (violation-id uint))
    (map-get? violations { violation-id: violation-id })
)

(define-read-only (get-citation (citation-id uint))
    (map-get? citations { citation-id: citation-id })
)

(define-read-only (get-enforcement-action (enforcement-id uint))
    (map-get? enforcement-actions { enforcement-id: enforcement-id })
)

(define-read-only (get-inspector (inspector-id principal))
    (map-get? inspectors { inspector-id: inspector-id })
)

(define-read-only (get-compliance-metrics (license-id uint) (period uint))
    (map-get? compliance-metrics { license-id: license-id, period: period })
)

(define-read-only (is-authorized (user principal))
    (default-to false (get authorized (map-get? authorized-users { user: user })))
)

(define-read-only (is-license-valid (license-id uint))
    (match (get-license license-id)
        license
            (and 
                (get is-active license)
                (> (get expiration-date license) block-height)
                (is-eq (get status license) "active")
            )
        false
    )
)

(define-read-only (calculate-compliance-score (license-id uint))
    (match (get-license license-id)
        license
            (let
                (
                    (base-score u100)
                    (violation-count (get total-violations license))
                    (penalty (* violation-count u5))
                )
                (if (>= base-score penalty)
                    (- base-score penalty)
                    u0
                )
            )
        u0
    )
)

;; Public functions

;; Register new liquor license
(define-public (register-license
    (establishment-id principal)
    (establishment-name (string-ascii 200))
    (business-address (string-ascii 300))
    (owner-name (string-ascii 200))
    (license-type (string-ascii 50))
    (license-class (string-ascii 50))
    (issue-date uint)
    (expiration-date uint)
    (seating-capacity uint))
    (let
        (
            (new-license-id (+ (var-get license-counter) u1))
        )
        (asserts! (is-authorized tx-sender) err-not-authorized)
        (asserts! (is-none (map-get? establishment-licenses { establishment-id: establishment-id })) err-already-exists)
        (asserts! (> expiration-date issue-date) err-invalid-input)
        
        (map-set licenses
            { license-id: new-license-id }
            {
                establishment-id: establishment-id,
                establishment-name: establishment-name,
                business-address: business-address,
                owner-name: owner-name,
                license-type: license-type,
                license-class: license-class,
                issue-date: issue-date,
                expiration-date: expiration-date,
                last-renewal-date: issue-date,
                status: "active",
                is-active: true,
                compliance-score: u100,
                total-violations: u0,
                risk-rating: "low",
                seating-capacity: seating-capacity,
                created-at: block-height
            }
        )
        
        (map-set establishment-licenses
            { establishment-id: establishment-id }
            { license-id: new-license-id }
        )
        
        (var-set license-counter new-license-id)
        (ok new-license-id)
    )
)

;; Process license renewal
(define-public (process-renewal
    (license-id uint)
    (new-expiration-date uint)
    (renewal-fee uint)
    (notes (string-ascii 300)))
    (let
        (
            (license-data (unwrap! (get-license license-id) err-not-found))
            (renewal-seq u1)
        )
        (asserts! (is-authorized tx-sender) err-not-authorized)
        (asserts! (> new-expiration-date (get expiration-date license-data)) err-invalid-input)
        
        ;; Update license
        (map-set licenses
            { license-id: license-id }
            (merge license-data {
                expiration-date: new-expiration-date,
                last-renewal-date: block-height,
                status: "active",
                is-active: true
            })
        )
        
        ;; Record renewal history
        (map-set renewal-history
            { license-id: license-id, renewal-sequence: renewal-seq }
            {
                renewal-date: block-height,
                previous-expiration: (get expiration-date license-data),
                new-expiration: new-expiration-date,
                renewal-fee-paid: renewal-fee,
                processed-by: tx-sender,
                notes: notes
            }
        )
        
        (ok true)
    )
)

;; Register inspector
(define-public (register-inspector
    (inspector-id principal)
    (inspector-name (string-ascii 200))
    (badge-number (string-ascii 50))
    (certification-level uint)
    (territory (string-ascii 100)))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-none (get-inspector inspector-id)) err-already-exists)
        
        (ok (map-set inspectors
            { inspector-id: inspector-id }
            {
                inspector-name: inspector-name,
                badge-number: badge-number,
                certification-level: certification-level,
                territory: territory,
                is-active: true,
                total-inspections: u0,
                inspections-this-month: u0
            }
        ))
    )
)

;; Schedule compliance inspection
(define-public (schedule-inspection
    (license-id uint)
    (inspector-id principal)
    (scheduled-date uint)
    (inspection-type (string-ascii 50)))
    (let
        (
            (new-inspection-id (+ (var-get inspection-counter) u1))
            (license-data (unwrap! (get-license license-id) err-not-found))
            (inspector-data (unwrap! (get-inspector inspector-id) err-not-found))
        )
        (asserts! (is-authorized tx-sender) err-not-authorized)
        (asserts! (get is-active license-data) err-invalid-status)
        (asserts! (get is-active inspector-data) err-not-authorized)
        
        (map-set inspections
            { inspection-id: new-inspection-id }
            {
                license-id: license-id,
                inspector-id: inspector-id,
                inspection-date: u0,
                inspection-type: inspection-type,
                scheduled-date: scheduled-date,
                completed: false,
                passed: false,
                findings: "",
                violations-found: u0,
                follow-up-required: false,
                follow-up-date: none,
                notes: ""
            }
        )
        
        (var-set inspection-counter new-inspection-id)
        (ok new-inspection-id)
    )
)

;; Complete inspection
(define-public (complete-inspection
    (inspection-id uint)
    (passed bool)
    (findings (string-ascii 500))
    (violations-found uint)
    (follow-up-required bool)
    (notes (string-ascii 500)))
    (let
        (
            (inspection-data (unwrap! (get-inspection inspection-id) err-not-found))
        )
        (asserts! (is-authorized tx-sender) err-not-authorized)
        (asserts! (not (get completed inspection-data)) err-invalid-status)
        
        (ok (map-set inspections
            { inspection-id: inspection-id }
            (merge inspection-data {
                inspection-date: block-height,
                completed: true,
                passed: passed,
                findings: findings,
                violations-found: violations-found,
                follow-up-required: follow-up-required,
                notes: notes
            })
        ))
    )
)

;; Record violation
(define-public (record-violation
    (license-id uint)
    (inspection-id (optional uint))
    (violation-type (string-ascii 100))
    (violation-code (string-ascii 20))
    (severity-level uint)
    (description (string-ascii 500))
    (evidence (string-ascii 300)))
    (let
        (
            (new-violation-id (+ (var-get violation-counter) u1))
            (license-data (unwrap! (get-license license-id) err-not-found))
        )
        (asserts! (is-authorized tx-sender) err-not-authorized)
        
        (map-set violations
            { violation-id: new-violation-id }
            {
                license-id: license-id,
                inspection-id: inspection-id,
                violation-type: violation-type,
                violation-code: violation-code,
                severity-level: severity-level,
                description: description,
                evidence: evidence,
                violation-date: block-height,
                reported-by: tx-sender,
                status: "open",
                corrected: false,
                correction-date: none,
                correction-evidence: none
            }
        )
        
        ;; Update license violation count
        (map-set licenses
            { license-id: license-id }
            (merge license-data {
                total-violations: (+ (get total-violations license-data) u1)
            })
        )
        
        (var-set violation-counter new-violation-id)
        (ok new-violation-id)
    )
)

;; Issue citation
(define-public (issue-citation
    (violation-id uint)
    (citation-number (string-ascii 50))
    (fine-amount uint)
    (due-date uint))
    (let
        (
            (new-citation-id (+ (var-get citation-counter) u1))
            (violation-data (unwrap! (get-violation violation-id) err-not-found))
        )
        (asserts! (is-authorized tx-sender) err-not-authorized)
        
        (map-set citations
            { citation-id: new-citation-id }
            {
                violation-id: violation-id,
                license-id: (get license-id violation-data),
                citation-number: citation-number,
                issue-date: block-height,
                fine-amount: fine-amount,
                paid: false,
                payment-date: none,
                due-date: due-date,
                payment-status: "unpaid"
            }
        )
        
        (var-set citation-counter new-citation-id)
        (ok new-citation-id)
    )
)

;; Record citation payment
(define-public (record-payment
    (citation-id uint))
    (let
        (
            (citation-data (unwrap! (get-citation citation-id) err-not-found))
        )
        (asserts! (is-authorized tx-sender) err-not-authorized)
        (asserts! (not (get paid citation-data)) err-invalid-status)
        
        (ok (map-set citations
            { citation-id: citation-id }
            (merge citation-data {
                paid: true,
                payment-date: (some block-height),
                payment-status: "paid"
            })
        ))
    )
)

;; Issue enforcement action
(define-public (issue-enforcement-action
    (license-id uint)
    (action-type (string-ascii 50))
    (violation-ids (string-ascii 200))
    (effective-date uint)
    (end-date (optional uint))
    (reason (string-ascii 500)))
    (let
        (
            (new-enforcement-id (+ (var-get enforcement-counter) u1))
            (license-data (unwrap! (get-license license-id) err-not-found))
        )
        (asserts! (is-authorized tx-sender) err-not-authorized)
        
        (map-set enforcement-actions
            { enforcement-id: new-enforcement-id }
            {
                license-id: license-id,
                action-type: action-type,
                violation-ids: violation-ids,
                effective-date: effective-date,
                end-date: end-date,
                reason: reason,
                issued-by: tx-sender,
                status: "active",
                appeal-filed: false,
                appeal-outcome: none
            }
        )
        
        ;; Update license status if suspended or revoked
        (if (is-eq action-type "suspension")
            (map-set licenses
                { license-id: license-id }
                (merge license-data {
                    status: "suspended",
                    is-active: false
                })
            )
            (if (is-eq action-type "revocation")
                (map-set licenses
                    { license-id: license-id }
                    (merge license-data {
                        status: "revoked",
                        is-active: false
                    })
                )
                true
            )
        )
        
        (var-set enforcement-counter new-enforcement-id)
        (ok new-enforcement-id)
    )
)

;; Mark violation as corrected
(define-public (mark-violation-corrected
    (violation-id uint)
    (correction-evidence (string-ascii 300)))
    (let
        (
            (violation-data (unwrap! (get-violation violation-id) err-not-found))
        )
        (asserts! (is-authorized tx-sender) err-not-authorized)
        (asserts! (not (get corrected violation-data)) err-invalid-status)
        
        (ok (map-set violations
            { violation-id: violation-id }
            (merge violation-data {
                corrected: true,
                correction-date: (some block-height),
                correction-evidence: (some correction-evidence),
                status: "corrected"
            })
        ))
    )
)

;; Update compliance score
(define-public (update-compliance-score
    (license-id uint)
    (new-score uint)
    (new-risk-rating (string-ascii 20)))
    (let
        (
            (license-data (unwrap! (get-license license-id) err-not-found))
        )
        (asserts! (is-authorized tx-sender) err-not-authorized)
        (asserts! (<= new-score u100) err-invalid-input)
        
        (ok (map-set licenses
            { license-id: license-id }
            (merge license-data {
                compliance-score: new-score,
                risk-rating: new-risk-rating
            })
        ))
    )
)

;; Suspend license
(define-public (suspend-license
    (license-id uint)
    (reason (string-ascii 500))
    (suspension-end-date uint))
    (let
        (
            (license-data (unwrap! (get-license license-id) err-not-found))
        )
        (asserts! (is-authorized tx-sender) err-not-authorized)
        (asserts! (get is-active license-data) err-invalid-status)
        
        (ok (map-set licenses
            { license-id: license-id }
            (merge license-data {
                status: "suspended",
                is-active: false
            })
        ))
    )
)

;; Reinstate license
(define-public (reinstate-license
    (license-id uint))
    (let
        (
            (license-data (unwrap! (get-license license-id) err-not-found))
        )
        (asserts! (is-authorized tx-sender) err-not-authorized)
        (asserts! (is-eq (get status license-data) "suspended") err-invalid-status)
        
        (ok (map-set licenses
            { license-id: license-id }
            (merge license-data {
                status: "active",
                is-active: true
            })
        ))
    )
)

;; Authorize user
(define-public (authorize-user (user principal) (role (string-ascii 30)))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set authorized-users 
            { user: user } 
            { authorized: true, role: role }
        ))
    )
)

;; Revoke user authorization
(define-public (revoke-user (user principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set authorized-users 
            { user: user } 
            { authorized: false, role: "" }
        ))
    )
)

