# Veto Council Feature - Architecture Overview

## System Architecture

```
┌─────────────────────────────────────────────────────────────┐
│         Omnichain Governance Contract                       │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│  ┌──────────────────────────────────────────────────────┐  │
│  │  Existing Features                                   │  │
│  ├──────────────────────────────────────────────────────┤  │
│  │  • Balance Synchronization (Multi-chain)            │  │
│  │  • Proposal Creation & Voting                       │  │
│  │  • Delegation System (Power Delegation)             │  │
│  │  • Proposal Execution                               │  │
│  └──────────────────────────────────────────────────────┘  │
│                                                             │
│  ┌──────────────────────────────────────────────────────┐  │
│  │  NEW: Veto Council Feature                          │  │
│  ├──────────────────────────────────────────────────────┤  │
│  │  • Veto Council Management                          │  │
│  │  • Proposal Veto Mechanism                          │  │
│  │  • Veto Window & Threshold Configuration            │  │
│  │  • Veto Audit Trail                                 │  │
│  └──────────────────────────────────────────────────────┘  │
│                                                             │
└─────────────────────────────────────────────────────────────┘
```

---

## Data Flow Diagram

```
┌─────────────────────────────────────────────────────────────┐
│                    Veto Council Feature                     │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│  Configuration Layer (Owner-Only)                          │
│  ┌──────────────────────────────────────────────────────┐  │
│  │ add-vetoer → veto-council map                        │  │
│  │ remove-vetoer → veto-council map                     │  │
│  │ set-veto-window → veto-window-blocks var            │  │
│  │ set-veto-threshold → veto-threshold var             │  │
│  └──────────────────────────────────────────────────────┘  │
│                           ↓                                 │
│  Veto Operation Layer (Council Members)                    │
│  ┌──────────────────────────────────────────────────────┐  │
│  │ veto-proposal                                        │  │
│  │   ├─ Check: is-vetoer(tx-sender)                    │  │
│  │   ├─ Check: is-veto-window-open(proposal-id)       │  │
│  │   ├─ Check: not already vetoed                      │  │
│  │   ├─ Store: proposal-vetoes map                     │  │
│  │   ├─ Update: veto-counts map                        │  │
│  │   └─ If threshold reached: mark proposal executed   │  │
│  └──────────────────────────────────────────────────────┘  │
│                           ↓                                 │
│  Query Layer (Anyone)                                      │
│  ┌──────────────────────────────────────────────────────┐  │
│  │ is-vetoer(user) → bool                              │  │
│  │ get-veto-count(proposal-id) → uint                  │  │
│  │ get-proposal-veto(proposal-id, vetoer) → optional   │  │
│  │ is-veto-window-open(proposal-id) → bool             │  │
│  └──────────────────────────────────────────────────────┘  │
│                                                             │
└─────────────────────────────────────────────────────────────┘
```

---

## Data Structure Relationships

```
veto-council (principal → bool)
    ↓
    Used by: is-vetoer()
    Used by: veto-proposal() [authorization check]

veto-window-blocks (uint)
    ↓
    Used by: is-veto-window-open()
    Used by: veto-proposal() [window check]
    Configured by: set-veto-window()

veto-threshold (uint)
    ↓
    Used by: veto-proposal() [threshold check]
    Configured by: set-veto-threshold()

proposal-vetoes ({ proposal-id, vetoer } → { timestamp, reason })
    ↓
    Written by: veto-proposal()
    Read by: get-proposal-veto()
    Provides: Audit trail

veto-counts (proposal-id → uint)
    ↓
    Written by: veto-proposal()
    Read by: get-veto-count()
    Triggers: Automatic rejection at threshold
```

---

## Function Call Hierarchy

```
Owner Functions (Authorization: is-eq tx-sender contract-owner)
├── add-vetoer(principal)
│   └── map-set veto-council
├── remove-vetoer(principal)
│   └── map-delete veto-council
├── set-veto-window(uint)
│   └── var-set veto-window-blocks
└── set-veto-threshold(uint)
    └── var-set veto-threshold

Council Member Functions (Authorization: is-vetoer tx-sender)
└── veto-proposal(uint, string-utf8)
    ├── get-proposal() [retrieve proposal]
    ├── get-proposal-veto() [check duplicate]
    ├── is-veto-window-open() [check window]
    ├── map-set proposal-vetoes [record veto]
    ├── get-veto-count() [get current count]
    ├── map-set veto-counts [update count]
    └── If threshold reached:
        └── map-set proposals [mark executed]

Public Query Functions (No Authorization)
├── is-vetoer(principal)
│   └── map-get? veto-council
├── get-veto-count(uint)
│   └── map-get? veto-counts
├── get-proposal-veto(uint, principal)
│   └── map-get? proposal-vetoes
└── is-veto-window-open(uint)
    ├── get-proposal()
    └── Calculate: voting-start + veto-window-blocks
```

---

## State Transitions

```
Proposal States with Veto:

Created
  ├─ Voting Phase (veto window open)
  │  ├─ Veto cast (count < threshold)
  │  │  └─ Continue voting
  │  └─ Veto cast (count >= threshold)
  │     └─ REJECTED (executed = true)
  │
  └─ Voting Phase (veto window closed)
     ├─ For votes > Against votes
     │  └─ Can be executed
     └─ Against votes >= For votes
        └─ Rejected
```

---

## Error Handling Flow

```
veto-proposal() Error Handling:

Input: proposal-id, reason

Step 1: Get proposal
  └─ If not found → err-not-found

Step 2: Check authorization
  └─ If not vetoer → err-not-vetoer

Step 3: Check veto window
  └─ If window closed → err-veto-window-closed

Step 4: Check duplicate veto
  └─ If already vetoed → err-already-vetoed

Step 5: Check proposal state
  └─ If already executed → err-expired

Step 6: Execute veto
  └─ Success → ok true
```

---

## Integration Points

```
Veto Council ←→ Existing Features

Veto Council ←→ Proposals
  • Reads: proposal data (voting-start, executed)
  • Writes: executed flag (when threshold reached)

Veto Council ←→ Voting System
  • Independent: Veto window ≠ Voting window
  • Complementary: Both can affect proposal outcome

Veto Council ←→ Delegation System
  • Independent: Veto power ≠ Voting power
  • Separate: Different authorization mechanisms

Veto Council ←→ Balance System
  • Independent: No balance requirements for veto
  • Separate: Veto authority managed separately
```

---

## Security Model

```
Authorization Layers:

Layer 1: Owner-Only Functions
  └─ Veto council management
  └─ Configuration parameters

Layer 2: Council-Member Functions
  └─ Veto casting
  └─ Requires: is-vetoer(tx-sender) = true

Layer 3: Public Query Functions
  └─ No authorization required
  └─ Read-only operations

Validation Layers:

Layer 1: Input Validation
  └─ Proposal exists
  └─ Amounts > 0

Layer 2: State Validation
  └─ Veto window open
  └─ Not already vetoed
  └─ Proposal not executed

Layer 3: Authorization Validation
  └─ Caller is vetoer
  └─ Caller is owner (for config)
```

---

## Performance Characteristics

```
Function Complexity:

O(1) Operations:
  • add-vetoer: Map insert
  • remove-vetoer: Map delete
  • set-veto-window: Variable set
  • set-veto-threshold: Variable set
  • is-vetoer: Map lookup
  • get-veto-count: Map lookup
  • get-proposal-veto: Map lookup
  • veto-proposal: Multiple map operations

O(n) Operations:
  • None (all operations are O(1))

Storage:
  • veto-council: O(m) where m = number of vetoers
  • proposal-vetoes: O(p*v) where p = proposals, v = vetoes per proposal
  • veto-counts: O(p) where p = number of proposals
```

---

**Architecture Status**: ✅ CLEAN, SCALABLE, SECURE

