;; supplier-quality-verification-system
;; Manages supplier onboarding, quality assessments, performance tracking,
;; certification lifecycle, and evaluator authorization workflows on-chain.
;; Enforces score thresholds and assessment minimums before issuing certifications.

(define-constant contract-admin tx-sender)
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-SUPPLIER-NOT-FOUND (err u101))
(define-constant ERR-SUPPLIER-ALREADY-REGISTERED (err u102))
(define-constant ERR-INVALID-QUALITY-SCORE (err u103))
(define-constant ERR-ASSESSMENT-NOT-FOUND (err u104))
(define-constant ERR-SUPPLIER-SUSPENDED-STATUS (err u105))
(define-constant ERR-INVALID-STATUS-VALUE (err u106))
(define-constant ERR-INSUFFICIENT-ASSESSMENT-COUNT (err u107))
(define-constant ERR-INVALID-INPUT-DATA (err u109))
(define-constant ERR-INVALID-PRINCIPAL-ADDRESS (err u110))

(define-data-var next-supplier-id uint u1)
(define-data-var next-assessment-id uint u1)
(define-data-var required-certification-score uint u80)
(define-data-var certification-lifespan-blocks uint u8760)

(define-map supplier-registry
    { supplier-id: uint }
    {
        company-name: (string-ascii 100),
        contact-info: (string-ascii 200),
        registered-at-block: uint,
        status: (string-ascii 20),
        total-assessments: uint,
        rolling-average-score: uint,
        last-assessed-at-block: uint,
        held-certifications: (list 10 (string-ascii 50))
    }
)

(define-map company-name-index
    { company-name: (string-ascii 100) }
    { supplier-id: uint }
)

(define-map assessment-registry
    { assessment-id: uint }
    {
        supplier-id: uint,
        submitted-by: principal,
        assessed-at-block: uint,
        product-quality-score: uint,
        compliance-score: uint,
        delivery-score: uint,
        overall-score: uint,
        evaluator-notes: (string-ascii 500),
        is-verified: bool
    }
)

(define-map supplier-assessment-index
    { supplier-id: uint }
    { assessment-ids: (list 50 uint) }
)

(define-map evaluator-registry
    { evaluator: principal }
    {
        is-authorized: bool,
        authorized-by: principal,
        authorized-at-block: uint
    }
)

(define-map certification-registry
    { supplier-id: uint, cert-name: (string-ascii 50) }
    {
        issued-at-block: uint,
        expires-at-block: uint,
        issued-by: principal,
        cert-status: (string-ascii 20)
    }
)

(define-private (is-contract-admin)
    (is-eq tx-sender contract-admin)
)

(define-private (is-authorized-evaluator (evaluator principal))
    (default-to false (get is-authorized (map-get? evaluator-registry { evaluator: evaluator })))
)

(define-private (calculate-overall-score (quality-score uint) (compliance-score uint) (delivery-score uint))
    (/ (+ quality-score compliance-score delivery-score) u3)
)

(define-private (is-valid-score (score uint))
    (and (<= score u100) (>= score u0))
)

(define-private (current-block-height)
    burn-block-height
)

(define-private (is-valid-principal (target-principal principal))
    (not (is-eq target-principal 'SP000000000000000000002Q6VF78))
)

(define-private (is-valid-supplier-id (supplier-id uint))
    (and (> supplier-id u0) (< supplier-id (var-get next-supplier-id)))
)

(define-private (is-non-empty-string (input (string-ascii 500)))
    (and (> (len input) u0) (<= (len input) u500))
)

(define-private (is-valid-contact-info (contact (string-ascii 200)))
    (and (> (len contact) u0) (<= (len contact) u200))
)

(define-private (is-valid-company-name (name (string-ascii 100)))
    (and (> (len name) u0) (<= (len name) u100))
)

(define-private (is-valid-cert-name (cert-name (string-ascii 50)))
    (and (> (len cert-name) u0) (<= (len cert-name) u50))
)

(define-private (update-supplier-score-average (supplier-id uint) (new-score uint))
    (let (
        (supplier (unwrap! (map-get? supplier-registry { supplier-id: supplier-id }) (err u0)))
        (prior-count (get total-assessments supplier))
        (prior-average (get rolling-average-score supplier))
        (updated-count (+ prior-count u1))
        (updated-average (/ (+ (* prior-average prior-count) new-score) updated-count))
    )
    (map-set supplier-registry
        { supplier-id: supplier-id }
        (merge supplier {
            total-assessments: updated-count,
            rolling-average-score: updated-average,
            last-assessed-at-block: (current-block-height)
        })
    )
    (ok updated-average))
)

(define-private (add-assessment-to-supplier-history (supplier-id uint) (assessment-id uint))
    (let (
        (existing-history (default-to
            { assessment-ids: (list) }
            (map-get? supplier-assessment-index { supplier-id: supplier-id })
        ))
        (current-ids (get assessment-ids existing-history))
    )
    (map-set supplier-assessment-index
        { supplier-id: supplier-id }
        { assessment-ids: (unwrap! (as-max-len? (append current-ids assessment-id) u50) (err u0)) }
    )
    (ok true))
)

(define-public (authorize-evaluator (evaluator principal))
    (begin
        (asserts! (is-contract-admin) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-valid-principal evaluator) ERR-INVALID-PRINCIPAL-ADDRESS)
        (map-set evaluator-registry
            { evaluator: evaluator }
            {
                is-authorized: true,
                authorized-by: tx-sender,
                authorized-at-block: (current-block-height)
            }
        )
        (ok true)
    )
)

(define-public (deauthorize-evaluator (evaluator principal))
    (begin
        (asserts! (is-contract-admin) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-valid-principal evaluator) ERR-INVALID-PRINCIPAL-ADDRESS)
        (map-delete evaluator-registry { evaluator: evaluator })
        (ok true)
    )
)

(define-public (set-certification-score-threshold (new-threshold uint))
    (begin
        (asserts! (is-contract-admin) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-valid-score new-threshold) ERR-INVALID-QUALITY-SCORE)
        (var-set required-certification-score new-threshold)
        (ok true)
    )
)

(define-public (set-certification-lifespan (new-lifespan-blocks uint))
    (begin
        (asserts! (is-contract-admin) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (> new-lifespan-blocks u0) ERR-INVALID-INPUT-DATA)
        (var-set certification-lifespan-blocks new-lifespan-blocks)
        (ok true)
    )
)

(define-public (register-supplier (company-name (string-ascii 100)) (contact-info (string-ascii 200)))
    (let (
        (new-id (var-get next-supplier-id))
    )
    (asserts! (is-valid-company-name company-name) ERR-INVALID-INPUT-DATA)
    (asserts! (is-valid-contact-info contact-info) ERR-INVALID-INPUT-DATA)
    (asserts! (is-none (map-get? company-name-index { company-name: company-name })) ERR-SUPPLIER-ALREADY-REGISTERED)
    (map-set supplier-registry
        { supplier-id: new-id }
        {
            company-name: company-name,
            contact-info: contact-info,
            registered-at-block: (current-block-height),
            status: "active",
            total-assessments: u0,
            rolling-average-score: u0,
            last-assessed-at-block: u0,
            held-certifications: (list)
        }
    )
    (map-set company-name-index
        { company-name: company-name }
        { supplier-id: new-id }
    )
    (var-set next-supplier-id (+ new-id u1))
    (ok new-id))
)

(define-public (update-supplier-status (supplier-id uint) (new-status (string-ascii 20)))
    (let (
        (supplier (unwrap! (map-get? supplier-registry { supplier-id: supplier-id }) ERR-SUPPLIER-NOT-FOUND))
    )
    (asserts! (is-contract-admin) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-valid-supplier-id supplier-id) ERR-INVALID-INPUT-DATA)
    (asserts! (or (is-eq new-status "active")
                  (is-eq new-status "suspended")
                  (is-eq new-status "inactive")) ERR-INVALID-STATUS-VALUE)
    (map-set supplier-registry
        { supplier-id: supplier-id }
        (merge supplier { status: new-status })
    )
    (ok true))
)

(define-public (submit-quality-assessment
    (supplier-id uint)
    (product-quality-score uint)
    (compliance-score uint)
    (delivery-score uint)
    (evaluator-notes (string-ascii 500))
)
    (let (
        (new-assessment-id (var-get next-assessment-id))
        (supplier (unwrap! (map-get? supplier-registry { supplier-id: supplier-id }) ERR-SUPPLIER-NOT-FOUND))
        (computed-overall-score (calculate-overall-score product-quality-score compliance-score delivery-score))
    )
    (asserts! (is-authorized-evaluator tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-valid-supplier-id supplier-id) ERR-INVALID-INPUT-DATA)
    (asserts! (is-eq (get status supplier) "active") ERR-SUPPLIER-SUSPENDED-STATUS)
    (asserts! (is-valid-score product-quality-score) ERR-INVALID-QUALITY-SCORE)
    (asserts! (is-valid-score compliance-score) ERR-INVALID-QUALITY-SCORE)
    (asserts! (is-valid-score delivery-score) ERR-INVALID-QUALITY-SCORE)
    (asserts! (is-non-empty-string evaluator-notes) ERR-INVALID-INPUT-DATA)
    (map-set assessment-registry
        { assessment-id: new-assessment-id }
        {
            supplier-id: supplier-id,
            submitted-by: tx-sender,
            assessed-at-block: (current-block-height),
            product-quality-score: product-quality-score,
            compliance-score: compliance-score,
            delivery-score: delivery-score,
            overall-score: computed-overall-score,
            evaluator-notes: evaluator-notes,
            is-verified: true
        }
    )
    (try! (add-assessment-to-supplier-history supplier-id new-assessment-id))
    (try! (update-supplier-score-average supplier-id computed-overall-score))
    (var-set next-assessment-id (+ new-assessment-id u1))
    (ok new-assessment-id))
)

(define-public (issue-certification
    (supplier-id uint)
    (cert-name (string-ascii 50))
)
    (let (
        (supplier (unwrap! (map-get? supplier-registry { supplier-id: supplier-id }) ERR-SUPPLIER-NOT-FOUND))
        (average-score (get rolling-average-score supplier))
        (assessment-count (get total-assessments supplier))
        (issue-block (current-block-height))
        (expiry-block (+ issue-block (var-get certification-lifespan-blocks)))
    )
    (asserts! (is-contract-admin) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-valid-supplier-id supplier-id) ERR-INVALID-INPUT-DATA)
    (asserts! (is-valid-cert-name cert-name) ERR-INVALID-INPUT-DATA)
    (asserts! (is-eq (get status supplier) "active") ERR-SUPPLIER-SUSPENDED-STATUS)
    (asserts! (>= assessment-count u3) ERR-INSUFFICIENT-ASSESSMENT-COUNT)
    (asserts! (>= average-score (var-get required-certification-score)) ERR-INVALID-QUALITY-SCORE)
    (map-set certification-registry
        { supplier-id: supplier-id, cert-name: cert-name }
        {
            issued-at-block: issue-block,
            expires-at-block: expiry-block,
            issued-by: tx-sender,
            cert-status: "valid"
        }
    )
    (let (
        (current-certs (get held-certifications supplier))
        (updated-certs (unwrap! (as-max-len? (append current-certs cert-name) u10) (err u0)))
    )
    (map-set supplier-registry
        { supplier-id: supplier-id }
        (merge supplier { held-certifications: updated-certs })
    )
    (ok true)))
)

(define-public (revoke-certification
    (supplier-id uint)
    (cert-name (string-ascii 50))
)
    (let (
        (cert (unwrap! (map-get? certification-registry
            { supplier-id: supplier-id, cert-name: cert-name })
            ERR-ASSESSMENT-NOT-FOUND))
    )
    (asserts! (is-contract-admin) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-valid-supplier-id supplier-id) ERR-INVALID-INPUT-DATA)
    (asserts! (is-valid-cert-name cert-name) ERR-INVALID-INPUT-DATA)
    (map-set certification-registry
        { supplier-id: supplier-id, cert-name: cert-name }
        (merge cert { cert-status: "revoked" })
    )
    (ok true))
)

(define-public (emergency-suspend-supplier (supplier-id uint))
    (let (
        (supplier (unwrap! (map-get? supplier-registry { supplier-id: supplier-id }) ERR-SUPPLIER-NOT-FOUND))
    )
    (asserts! (is-contract-admin) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-valid-supplier-id supplier-id) ERR-INVALID-INPUT-DATA)
    (map-set supplier-registry
        { supplier-id: supplier-id }
        (merge supplier { status: "suspended" })
    )
    (ok true))
)

(define-read-only (get-supplier (supplier-id uint))
    (map-get? supplier-registry { supplier-id: supplier-id })
)

(define-read-only (get-supplier-by-name (company-name (string-ascii 100)))
    (let (
        (lookup-result (map-get? company-name-index { company-name: company-name }))
    )
    (if (is-some lookup-result)
        (map-get? supplier-registry { supplier-id: (get supplier-id (unwrap-panic lookup-result)) })
        none
    ))
)

(define-read-only (get-assessment (assessment-id uint))
    (map-get? assessment-registry { assessment-id: assessment-id })
)

(define-read-only (get-supplier-assessment-history (supplier-id uint))
    (map-get? supplier-assessment-index { supplier-id: supplier-id })
)

(define-read-only (is-certification-active (supplier-id uint) (cert-name (string-ascii 50)))
    (let (
        (cert-data (map-get? certification-registry { supplier-id: supplier-id, cert-name: cert-name }))
    )
    (if (is-some cert-data)
        (let ((cert (unwrap-panic cert-data)))
            (and
                (is-eq (get cert-status cert) "valid")
                (> (get expires-at-block cert) (current-block-height))
            ))
        false
    ))
)

(define-read-only (get-certification (supplier-id uint) (cert-name (string-ascii 50)))
    (map-get? certification-registry { supplier-id: supplier-id, cert-name: cert-name })
)

(define-read-only (get-evaluator-authorization-status (evaluator principal))
    (is-authorized-evaluator evaluator)
)

(define-read-only (get-contract-config)
    {
        admin: contract-admin,
        next-supplier-id: (var-get next-supplier-id),
        next-assessment-id: (var-get next-assessment-id),
        required-certification-score: (var-get required-certification-score),
        certification-lifespan-blocks: (var-get certification-lifespan-blocks)
    }
)

(define-read-only (get-supplier-performance-summary (supplier-id uint))
    (let (
        (supplier-data (map-get? supplier-registry { supplier-id: supplier-id }))
    )
    (if (is-some supplier-data)
        (let ((supplier (unwrap-panic supplier-data)))
            (some {
                supplier-id: supplier-id,
                company-name: (get company-name supplier),
                status: (get status supplier),
                rolling-average-score: (get rolling-average-score supplier),
                total-assessments: (get total-assessments supplier),
                last-assessed-at-block: (get last-assessed-at-block supplier),
                held-certifications: (get held-certifications supplier)
            }))
        none
    ))
)

(define-read-only (meets-performance-threshold (supplier-id uint) (minimum-required-score uint))
    (let (
        (supplier-data (map-get? supplier-registry { supplier-id: supplier-id }))
    )
    (if (is-some supplier-data)
        (let ((supplier (unwrap-panic supplier-data)))
            (and
                (is-eq (get status supplier) "active")
                (>= (get rolling-average-score supplier) minimum-required-score)
                (> (get total-assessments supplier) u0)
            ))
        false
    ))
)

(define-read-only (get-top-performing-suppliers (min-assessment-count uint))
    (let (
        (is-valid-filter (> min-assessment-count u0))
    )
    (if is-valid-filter
        (ok "Query accepted: top supplier rankings require off-chain indexing and aggregation for optimal performance")
        (err ERR-INVALID-INPUT-DATA)
    ))
)

(begin
    (try! (authorize-evaluator contract-admin))
    (print "supplier-quality-verification-system initialized successfully")
)