# Supplier Quality Verification System

## Overview

The `supplier-quality-verification-system` is a Clarity smart contract deployed on the Stacks blockchain. It provides a fully on-chain framework for managing supplier onboarding, quality assessments, performance tracking, certification lifecycle management, and evaluator authorization workflows. The contract enforces configurable score thresholds and minimum assessment counts before certifications can be issued.

---

## Features

- Supplier registration and lifecycle management (active, suspended, inactive)
- Authorized evaluator management controlled by the contract admin
- Structured quality assessments covering product quality, compliance, and delivery
- Rolling average score tracking per supplier
- Certification issuance, expiry tracking, and revocation
- Configurable certification score thresholds and lifespan (in blocks)
- Read-only performance queries and certification status checks

---

## Contract Constants and Error Codes

| Constant | Value | Description |
|---|---|---|
| `ERR-UNAUTHORIZED-ACCESS` | u100 | Caller is not authorized for the action |
| `ERR-SUPPLIER-NOT-FOUND` | u101 | Supplier ID does not exist |
| `ERR-SUPPLIER-ALREADY-REGISTERED` | u102 | Company name is already registered |
| `ERR-INVALID-QUALITY-SCORE` | u103 | Score is out of the 0-100 range or below threshold |
| `ERR-ASSESSMENT-NOT-FOUND` | u104 | Assessment or certification record not found |
| `ERR-SUPPLIER-SUSPENDED-STATUS` | u105 | Supplier is not active |
| `ERR-INVALID-STATUS-VALUE` | u106 | Status string is not a recognized value |
| `ERR-INSUFFICIENT-ASSESSMENT-COUNT` | u107 | Supplier has fewer than 3 assessments |
| `ERR-INVALID-INPUT-DATA` | u109 | Input string or value is empty or out of range |
| `ERR-INVALID-PRINCIPAL-ADDRESS` | u110 | Principal provided is the burn address |

---

## Data Variables

| Variable | Default | Description |
|---|---|---|
| `next-supplier-id` | u1 | Auto-incrementing supplier ID counter |
| `next-assessment-id` | u1 | Auto-incrementing assessment ID counter |
| `required-certification-score` | u80 | Minimum rolling average score to issue a certification |
| `certification-lifespan-blocks` | u8760 | Number of blocks a certification remains valid |

---

## Data Maps

### `supplier-registry`
Stores core supplier data keyed by `supplier-id`.

| Field | Type | Description |
|---|---|---|
| `company-name` | string-ascii 100 | Legal company name |
| `contact-info` | string-ascii 200 | Contact details |
| `registered-at-block` | uint | Block height at registration |
| `status` | string-ascii 20 | One of: active, suspended, inactive |
| `total-assessments` | uint | Count of submitted assessments |
| `rolling-average-score` | uint | Weighted rolling average of overall scores |
| `last-assessed-at-block` | uint | Block height of the most recent assessment |
| `held-certifications` | list of up to 10 cert names | Certifications currently held |

### `company-name-index`
Maps company names to supplier IDs for name-based lookup.

### `assessment-registry`
Stores individual assessment records keyed by `assessment-id`.

| Field | Type | Description |
|---|---|---|
| `supplier-id` | uint | Associated supplier |
| `submitted-by` | principal | Evaluator who submitted the assessment |
| `assessed-at-block` | uint | Block height at submission |
| `product-quality-score` | uint | Score out of 100 |
| `compliance-score` | uint | Score out of 100 |
| `delivery-score` | uint | Score out of 100 |
| `overall-score` | uint | Average of the three scores |
| `evaluator-notes` | string-ascii 500 | Evaluator commentary |
| `is-verified` | bool | Always true upon submission |

### `supplier-assessment-index`
Maps supplier IDs to a list of up to 50 assessment IDs for history retrieval.

### `evaluator-registry`
Tracks authorized evaluators.

| Field | Type | Description |
|---|---|---|
| `is-authorized` | bool | Whether the evaluator is currently authorized |
| `authorized-by` | principal | Admin who granted authorization |
| `authorized-at-block` | uint | Block height of authorization |

### `certification-registry`
Stores certifications keyed by `(supplier-id, cert-name)`.

| Field | Type | Description |
|---|---|---|
| `issued-at-block` | uint | Block height of issuance |
| `expires-at-block` | uint | Block height of expiry |
| `issued-by` | principal | Admin who issued the certification |
| `cert-status` | string-ascii 20 | One of: valid, revoked |

---

## Public Functions

### Admin Functions

#### `authorize-evaluator (evaluator principal)`
Grants a principal the ability to submit quality assessments. Only callable by the contract admin.

#### `deauthorize-evaluator (evaluator principal)`
Removes a principal from the evaluator registry. Only callable by the contract admin.

#### `set-certification-score-threshold (new-threshold uint)`
Updates the minimum rolling average score required to issue a certification. Must be between 0 and 100. Only callable by the contract admin.

#### `set-certification-lifespan (new-lifespan-blocks uint)`
Updates the number of blocks for which a newly issued certification will be valid. Must be greater than 0. Only callable by the contract admin.

#### `update-supplier-status (supplier-id uint) (new-status string-ascii 20)`
Sets a supplier's status to one of `active`, `suspended`, or `inactive`. Only callable by the contract admin.

#### `issue-certification (supplier-id uint) (cert-name string-ascii 50)`
Issues a named certification to a supplier. Requires the supplier to be active, have at least 3 assessments on record, and have a rolling average score at or above the configured threshold. Only callable by the contract admin.

#### `revoke-certification (supplier-id uint) (cert-name string-ascii 50)`
Sets the status of an existing certification to `revoked`. Only callable by the contract admin.

#### `emergency-suspend-supplier (supplier-id uint)`
Immediately sets a supplier's status to `suspended`. Only callable by the contract admin.

---

### Open Functions

#### `register-supplier (company-name string-ascii 100) (contact-info string-ascii 200)`
Registers a new supplier and returns the assigned supplier ID. Company names must be unique. Returns `(ok uint)` with the new supplier ID on success.

#### `submit-quality-assessment (supplier-id uint) (product-quality-score uint) (compliance-score uint) (delivery-score uint) (evaluator-notes string-ascii 500)`
Submits a quality assessment for an active supplier. Only callable by authorized evaluators. All three scores must be between 0 and 100. The overall score is the arithmetic mean of the three component scores, and the supplier's rolling average is updated automatically. Returns `(ok uint)` with the new assessment ID on success.

---

## Read-Only Functions

| Function | Description |
|---|---|
| `get-supplier (supplier-id uint)` | Returns full supplier record or `none` |
| `get-supplier-by-name (company-name string-ascii 100)` | Looks up a supplier by company name |
| `get-assessment (assessment-id uint)` | Returns full assessment record or `none` |
| `get-supplier-assessment-history (supplier-id uint)` | Returns list of assessment IDs for a supplier |
| `get-certification (supplier-id uint) (cert-name string-ascii 50)` | Returns certification record or `none` |
| `is-certification-active (supplier-id uint) (cert-name string-ascii 50)` | Returns `true` if certification is valid and not expired |
| `get-evaluator-authorization-status (evaluator principal)` | Returns `true` if the evaluator is authorized |
| `get-contract-config` | Returns admin principal and all current configuration values |
| `get-supplier-performance-summary (supplier-id uint)` | Returns a summary tuple with status, scores, and certifications |
| `meets-performance-threshold (supplier-id uint) (minimum-required-score uint)` | Returns `true` if supplier is active, has assessments, and meets the given score |
| `get-top-performing-suppliers (min-assessment-count uint)` | Returns an informational message; full rankings require off-chain indexing |

---

## Certification Eligibility Rules

A supplier must satisfy all of the following before a certification can be issued:

1. The supplier must exist in the registry.
2. The supplier's status must be `active`.
3. The supplier must have at least **3** completed assessments on record.
4. The supplier's rolling average overall score must be greater than or equal to the `required-certification-score` (default: **80**).

---

## Score Calculation

The overall score for each assessment is calculated as:

```
overall-score = (product-quality-score + compliance-score + delivery-score) / 3
```

The supplier's rolling average is updated after every assessment using the weighted formula:

```
updated-average = ((prior-average * prior-count) + new-score) / updated-count
```

This ensures the rolling average accurately reflects cumulative performance history.

---

## Initialization

On deployment, the contract automatically authorizes the deploying principal (`tx-sender`) as the initial evaluator. This allows the admin to immediately submit assessments without a separate authorization step.

---