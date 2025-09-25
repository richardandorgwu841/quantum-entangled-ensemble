;; Particle Entanglement Generator
;; Quantum laboratory system that creates and maintains entangled particle pairs
;; for embedding in clarinet components across multiple instruments

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_PARTICLE_NOT_FOUND (err u404))
(define-constant ERR_INSUFFICIENT_ENERGY (err u403))
(define-constant ERR_ENTANGLEMENT_FAILED (err u500))
(define-constant ERR_INVALID_PARTICLE_STATE (err u400))
(define-constant ERR_MAX_ENTANGLED_PAIRS_REACHED (err u429))
(define-constant ERR_PARTICLE_ALREADY_ENTANGLED (err u409))
(define-constant ERR_COHERENCE_LOST (err u422))
(define-constant ERR_LABORATORY_OFFLINE (err u503))
(define-constant ERR_INVALID_CLARINET_ID (err u402))

(define-constant MAX_ENTANGLED_PAIRS u64)
(define-constant MIN_COHERENCE_LEVEL u75)
(define-constant ENERGY_COST_PER_ENTANGLEMENT u100000)

;; Data Variables
(define-data-var laboratory-status bool true)
(define-data-var total-particles-created uint u0)
(define-data-var total-entangled-pairs uint u0)
(define-data-var quantum-energy-reserve uint u1000000)
(define-data-var next-particle-id uint u1)
(define-data-var coherence-maintenance-fee uint u5000)

;; Data Maps
(define-map particles
  { particle-id: uint }
  {
    creator: principal,
    quantum-state: (string-ascii 20),
    energy-level: uint,
    coherence-factor: uint,
    entangled-with: (optional uint),
    clarinet-assigned: (optional uint),
    creation-block: uint,
    last-measured: uint,
    stability-score: uint
  }
)

(define-map entanglement-pairs
  { pair-id: uint }
  {
    particle-a: uint,
    particle-b: uint,
    entanglement-strength: uint,
    creation-timestamp: uint,
    last-coherence-check: uint,
    pair-stability: uint,
    active: bool
  }
)

(define-map clarinet-instruments
  { instrument-id: uint }
  {
    owner: principal,
    particle-id: (optional uint),
    instrument-type: (string-ascii 50),
    calibration-status: bool,
    last-synchronization: uint,
    performance-metrics: uint
  }
)

(define-map laboratory-operators
  { operator: principal }
  {
    access-level: uint,
    total-particles-created: uint,
    successful-entanglements: uint,
    authorization-timestamp: uint
  }
)

;; Read-only functions
(define-read-only (get-particle-info (particle-id uint))
  (map-get? particles { particle-id: particle-id })
)

(define-read-only (get-entanglement-pair (pair-id uint))
  (map-get? entanglement-pairs { pair-id: pair-id })
)

(define-read-only (get-clarinet-info (instrument-id uint))
  (map-get? clarinet-instruments { instrument-id: instrument-id })
)

(define-read-only (get-laboratory-status)
  (var-get laboratory-status)
)

(define-read-only (get-quantum-energy-reserve)
  (var-get quantum-energy-reserve)
)

(define-read-only (get-total-particles)
  (var-get total-particles-created)
)

(define-read-only (get-total-entangled-pairs)
  (var-get total-entangled-pairs)
)

(define-read-only (calculate-coherence-decay (particle-id uint))
  (match (get-particle-info particle-id)
    particle-info
    (let (
      (blocks-since-creation (- stacks-block-height (get creation-block particle-info)))
      (decay-rate (/ blocks-since-creation u100))
    )
      (if (> decay-rate u50)
        u0
        (- u100 decay-rate)
      )
    )
    u0
  )
)

(define-read-only (is-particle-stable (particle-id uint))
  (let (
    (coherence (calculate-coherence-decay particle-id))
  )
    (>= coherence MIN_COHERENCE_LEVEL)
  )
)

;; Authorization functions
(define-read-only (is-laboratory-operator (user principal))
  (is-some (map-get? laboratory-operators { operator: user }))
)

(define-read-only (is-contract-owner (user principal))
  (is-eq user CONTRACT_OWNER)
)

;; Public functions
(define-public (initialize-laboratory)
  (begin
    (asserts! (is-contract-owner tx-sender) ERR_UNAUTHORIZED)
    (var-set laboratory-status true)
    (var-set quantum-energy-reserve u1000000)
    (ok "Laboratory initialized successfully")
  )
)

(define-public (add-laboratory-operator (operator principal) (access-level uint))
  (begin
    (asserts! (is-contract-owner tx-sender) ERR_UNAUTHORIZED)
    (map-set laboratory-operators
      { operator: operator }
      {
        access-level: access-level,
        total-particles-created: u0,
        successful-entanglements: u0,
        authorization-timestamp: stacks-block-height
      }
    )
    (ok "Laboratory operator added successfully")
  )
)

(define-public (create-quantum-particle (quantum-state (string-ascii 20)) (initial-energy uint))
  (let (
    (new-particle-id (var-get next-particle-id))
    (energy-cost ENERGY_COST_PER_ENTANGLEMENT)
  )
    (asserts! (get-laboratory-status) ERR_LABORATORY_OFFLINE)
    (asserts! (or (is-contract-owner tx-sender) (is-laboratory-operator tx-sender)) ERR_UNAUTHORIZED)
    (asserts! (>= (var-get quantum-energy-reserve) energy-cost) ERR_INSUFFICIENT_ENERGY)
    
    ;; Create the particle
    (map-set particles
      { particle-id: new-particle-id }
      {
        creator: tx-sender,
        quantum-state: quantum-state,
        energy-level: initial-energy,
        coherence-factor: u100,
        entangled-with: none,
        clarinet-assigned: none,
        creation-block: stacks-block-height,
        last-measured: stacks-block-height,
        stability-score: u100
      }
    )
    
    ;; Update state variables
    (var-set next-particle-id (+ new-particle-id u1))
    (var-set total-particles-created (+ (var-get total-particles-created) u1))
    (var-set quantum-energy-reserve (- (var-get quantum-energy-reserve) energy-cost))
    
    ;; Update operator stats
    (match (map-get? laboratory-operators { operator: tx-sender })
      operator-info
      (map-set laboratory-operators
        { operator: tx-sender }
        (merge operator-info { total-particles-created: (+ (get total-particles-created operator-info) u1) })
      )
      true
    )
    
    (ok new-particle-id)
  )
)

(define-public (entangle-particles (particle-a-id uint) (particle-b-id uint))
  (let (
    (particle-a (unwrap! (get-particle-info particle-a-id) ERR_PARTICLE_NOT_FOUND))
    (particle-b (unwrap! (get-particle-info particle-b-id) ERR_PARTICLE_NOT_FOUND))
    (pair-id (var-get total-entangled-pairs))
  )
    (asserts! (get-laboratory-status) ERR_LABORATORY_OFFLINE)
    (asserts! (or (is-contract-owner tx-sender) (is-laboratory-operator tx-sender)) ERR_UNAUTHORIZED)
    (asserts! (< (var-get total-entangled-pairs) MAX_ENTANGLED_PAIRS) ERR_MAX_ENTANGLED_PAIRS_REACHED)
    (asserts! (is-none (get entangled-with particle-a)) ERR_PARTICLE_ALREADY_ENTANGLED)
    (asserts! (is-none (get entangled-with particle-b)) ERR_PARTICLE_ALREADY_ENTANGLED)
    (asserts! (is-particle-stable particle-a-id) ERR_COHERENCE_LOST)
    (asserts! (is-particle-stable particle-b-id) ERR_COHERENCE_LOST)
    
    ;; Create entanglement pair
    (map-set entanglement-pairs
      { pair-id: pair-id }
      {
        particle-a: particle-a-id,
        particle-b: particle-b-id,
        entanglement-strength: u100,
        creation-timestamp: stacks-block-height,
        last-coherence-check: stacks-block-height,
        pair-stability: u100,
        active: true
      }
    )
    
    ;; Update particles with entanglement info
    (map-set particles
      { particle-id: particle-a-id }
      (merge particle-a { entangled-with: (some particle-b-id) })
    )
    
    (map-set particles
      { particle-id: particle-b-id }
      (merge particle-b { entangled-with: (some particle-a-id) })
    )
    
    ;; Update state
    (var-set total-entangled-pairs (+ (var-get total-entangled-pairs) u1))
    
    ;; Update operator stats
    (match (map-get? laboratory-operators { operator: tx-sender })
      operator-info
      (map-set laboratory-operators
        { operator: tx-sender }
        (merge operator-info { successful-entanglements: (+ (get successful-entanglements operator-info) u1) })
      )
      true
    )
    
    (ok pair-id)
  )
)

(define-public (assign-particle-to-clarinet (particle-id uint) (instrument-id uint) (instrument-type (string-ascii 50)))
  (let (
    (particle-info (unwrap! (get-particle-info particle-id) ERR_PARTICLE_NOT_FOUND))
  )
    (asserts! (get-laboratory-status) ERR_LABORATORY_OFFLINE)
    (asserts! (or (is-eq tx-sender (get creator particle-info)) (is-contract-owner tx-sender)) ERR_UNAUTHORIZED)
    (asserts! (is-none (get clarinet-assigned particle-info)) (err u410))
    (asserts! (is-particle-stable particle-id) ERR_COHERENCE_LOST)
    
    ;; Register clarinet instrument
    (map-set clarinet-instruments
      { instrument-id: instrument-id }
      {
        owner: tx-sender,
        particle-id: (some particle-id),
        instrument-type: instrument-type,
        calibration-status: false,
        last-synchronization: stacks-block-height,
        performance-metrics: u0
      }
    )
    
    ;; Update particle assignment
    (map-set particles
      { particle-id: particle-id }
      (merge particle-info { clarinet-assigned: (some instrument-id) })
    )
    
    (ok "Particle successfully assigned to clarinet")
  )
)

(define-public (perform-coherence-maintenance (particle-id uint))
  (let (
    (particle-info (unwrap! (get-particle-info particle-id) ERR_PARTICLE_NOT_FOUND))
    (maintenance-cost (var-get coherence-maintenance-fee))
  )
    (asserts! (>= (var-get quantum-energy-reserve) maintenance-cost) ERR_INSUFFICIENT_ENERGY)
    (asserts! (or (is-eq tx-sender (get creator particle-info)) (is-laboratory-operator tx-sender)) ERR_UNAUTHORIZED)
    
    ;; Reset coherence and update measurements
    (map-set particles
      { particle-id: particle-id }
      (merge particle-info 
        {
          coherence-factor: u100,
          last-measured: stacks-block-height,
          stability-score: (+ (get stability-score particle-info) u10)
        }
      )
    )
    
    ;; Deduct maintenance cost
    (var-set quantum-energy-reserve (- (var-get quantum-energy-reserve) maintenance-cost))
    
    (ok "Coherence maintenance completed successfully")
  )
)

(define-public (emergency-shutdown)
  (begin
    (asserts! (is-contract-owner tx-sender) ERR_UNAUTHORIZED)
    (var-set laboratory-status false)
    (ok "Laboratory emergency shutdown activated")
  )
)
