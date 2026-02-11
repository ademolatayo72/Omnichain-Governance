# Proposal Veto Mechanism with Veto Council

## Feature Overview

A sophisticated veto system that empowers designated governance members to veto proposals within a configurable time window, providing critical checks and balances for the omnichain governance protocol.

## Value Proposition

1. **Safety Net**: Prevents malicious or poorly-designed proposals from passing
2. **Governance Checks & Balances**: Creates a secondary approval layer for critical decisions
3. **Transparency**: Full audit trail of all veto actions with reasons and timestamps
4. **Flexibility**: Veto power can be granted/revoked dynamically by contract owner
5. **Developer Experience**: Simple, clean API for veto operations with clear error handling

## Implementation Details

### New Error Constants
- `err-not-vetoer (u107)`: Caller is not a member of the veto council
- `err-veto-window-closed (u108)`: Veto window has expired for the proposal
- `err-already-vetoed (u109)`: Caller has already vetoed this proposal

### New Data Structures

**Configuration Variables:**
- `veto-window-blocks`: Number of blocks during which a proposal can be vetoed (default: 100)
- `veto-threshold`: Number of vetoes required to automatically reject a proposal (default: 3)

**Maps:**
- `veto-council`: Tracks which principals have veto authority
- `proposal-vetoes`: Records individual veto actions with timestamp and reason
- `veto-counts`: Tracks total veto count per proposal

### New Read-Only Functions

1. `is-vetoer (user principal) -> bool`
   - Checks if a user is a member of the veto council

2. `get-veto-count (proposal-id uint) -> uint`
   - Returns the number of vetoes cast on a proposal

3. `get-proposal-veto (proposal-id uint, vetoer principal) -> optional`
   - Retrieves a specific veto record with timestamp and reason

4. `is-veto-window-open (proposal-id uint) -> bool`
   - Determines if a proposal is still within its veto window

### New Public Functions

1. `add-vetoer (vetoer principal) -> response`
   - Owner-only function to grant veto authority to a principal

2. `remove-vetoer (vetoer principal) -> response`
   - Owner-only function to revoke veto authority

3. `set-veto-window (blocks uint) -> response`
   - Owner-only function to adjust the veto window duration

4. `set-veto-threshold (threshold uint) -> response`
   - Owner-only function to adjust the number of vetoes needed to reject

5. `veto-proposal (proposal-id uint, reason string-utf8 256) -> response`
   - Allows veto council members to veto a proposal with a reason
   - Automatically marks proposal as executed if threshold is reached
   - Prevents double-voting and enforces veto window constraints

## Compilation Status

✅ **Clarinet Check: PASSED** - No compilation errors

## Integration Points

The veto mechanism integrates seamlessly with existing governance:
- Works alongside the delegation system
- Respects proposal voting windows
- Uses the same executed flag to prevent double-execution
- Maintains full audit trail for transparency

## Usage Example

```clarity
;; Add a vetoer (owner only)
(add-vetoer 'SP2EXAMPLE123)

;; Veto a proposal with reason
(veto-proposal u1 "Proposal contains security vulnerability")

;; Check if proposal can still be vetoed
(is-veto-window-open u1)

;; Query veto history
(get-proposal-veto u1 'SP2EXAMPLE123)
```

## Security Considerations

- Only contract owner can manage veto council membership
- Veto window prevents indefinite veto periods
- Threshold mechanism prevents single-actor veto abuse
- Full audit trail enables governance transparency
- Prevents duplicate vetoes from same member

