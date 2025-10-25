# Security Deposit Escrow Smart Contract

A robust Clarity smart contract for managing security deposits between landlords and tenants on the Stacks blockchain. This escrow system ensures fair, transparent, and secure handling of rental deposits with built-in dispute resolution.

## Features

### Core Functionality
- **Escrow Creation**: Any user can create an escrow between a landlord and tenant with a specified deposit amount
- **Dual Approval System**: Both parties must approve before funds can be released
- **Flexible Distribution**: Support for any percentage split (0-100%) between landlord and tenant
- **Automated Fee Collection**: Platform fee (default 2%) automatically deducted on release
- **Multi-Escrow Tracking**: Users can participate in up to 100 escrows simultaneously

### Security & Dispute Resolution
- **Dispute Filing**: Either party can file a dispute with a detailed reason (up to 256 characters)
- **Owner Arbitration**: Contract owner can resolve disputes and enforce fund distribution
- **Mutual Cancellation**: Escrows can be cancelled with full refund to tenant when both parties approve
- **State Management**: Four distinct states (Active, Completed, Disputed, Cancelled) prevent unauthorized actions

## Contract Architecture

### Data Structures

**Escrow States:**
- `state-active (u1)`: Escrow is active and awaiting approval
- `state-completed (u2)`: Funds have been distributed
- `state-disputed (u3)`: Dispute has been filed
- `state-cancelled (u4)`: Escrow has been cancelled

**Escrow Record:**
```clarity
{
  landlord: principal,
  tenant: principal,
  deposit-amount: uint,
  state: uint,
  created-at: uint,
  release-landlord: uint,
  release-tenant: uint,
  dispute-reason: (optional (string-utf8 256))
}
```

### Error Codes
- `u100`: Owner-only action
- `u101`: Escrow not found
- `u102`: Unauthorized access
- `u103`: Invalid state transition
- `u104`: Insufficient funds
- `u105`: Escrow already exists
- `u106`: Invalid amount
- `u107`: Dispute exists
- `u108`: Invalid release parameters

## Usage Guide

### Creating an Escrow

```clarity
(contract-call? .escrow create-escrow 
  'SP2LANDLORD... ;; landlord principal
  'SP2TENANT...   ;; tenant principal
  u1000000)       ;; deposit amount in microSTX
```

**Requirements:**
- Deposit amount must be greater than 0
- Landlord and tenant must be different addresses
- Caller must have sufficient STX balance

### Approving Release

Both landlord and tenant must approve:

```clarity
;; Landlord approves
(contract-call? .escrow approve-release u1)

;; Tenant approves
(contract-call? .escrow approve-release u1)
```

### Releasing Deposit

Once both parties approve, anyone can execute the release:

```clarity
(contract-call? .escrow release-deposit 
  u1    ;; escrow-id
  u70   ;; 70% to landlord
  u30)  ;; 30% to tenant
```

**Note:** Percentages must add up to exactly 100. Platform fee is deducted before distribution.

### Filing a Dispute

Either party can file a dispute:

```clarity
(contract-call? .escrow file-dispute 
  u1 
  u"Apartment had significant damage beyond normal wear")
```

### Resolving a Dispute

Only the contract owner can resolve disputes:

```clarity
(contract-call? .escrow resolve-dispute 
  u1    ;; escrow-id
  u80   ;; 80% to landlord
  u20)  ;; 20% to tenant
```

### Cancelling an Escrow

Both parties must approve release first, then either can cancel:

```clarity
(contract-call? .escrow cancel-escrow u1)
```

## Read-Only Functions

### Get Escrow Details
```clarity
(contract-call? .escrow get-escrow u1)
```

### Get Escrow Balance
```clarity
(contract-call? .escrow get-escrow-balance u1)
```

### Get User's Escrows
```clarity
(contract-call? .escrow get-user-escrows 'SP2USER...)
```

### Calculate Platform Fee
```clarity
(contract-call? .escrow get-platform-fee u1000000)
```

## Administrative Functions

### Set Platform Fee

Only the contract owner can adjust the platform fee (max 10%):

```clarity
(contract-call? .escrow set-platform-fee u3) ;; Set to 3%
```

## Security Considerations

### Built-in Protections
- ✅ **No Self-Dealing**: Landlord and tenant must be different addresses
- ✅ **State Validation**: Actions only allowed in appropriate states
- ✅ **Balance Tracking**: Prevents double-spending or over-withdrawal
- ✅ **Authorization Checks**: All sensitive functions verify caller identity
- ✅ **Amount Validation**: Prevents zero or invalid deposit amounts

### Best Practices
1. **Always verify escrow details** before creating or approving
2. **Document dispute reasons thoroughly** for arbitration
3. **Only use trusted contract owners** for dispute resolution
4. **Test with small amounts** before large deposits
5. **Keep track of your escrow IDs** for reference

## Example Workflow

### Happy Path (No Dispute)
1. Tenant creates escrow with deposit amount → STX transferred to contract
2. Both landlord and tenant approve release
3. Anyone calls `release-deposit` with agreed split
4. Funds distributed automatically with platform fee deducted
5. Escrow marked as completed

### Dispute Path
1. Tenant creates escrow with deposit amount
2. Landlord or tenant files dispute with reason
3. Contract owner reviews evidence off-chain
4. Owner calls `resolve-dispute` with fair distribution
5. Funds distributed according to owner's decision
6. Escrow marked as completed

### Cancellation Path
1. Tenant creates escrow with deposit amount
2. Both parties approve release (changed their minds)
3. Either party calls `cancel-escrow`
4. Full deposit refunded to tenant
5. Escrow marked as cancelled

## Development & Testing

### Prerequisites
- Clarity CLI or Clarinet for local testing
- Stacks blockchain testnet/mainnet access

### Testing Checklist
- [ ] Create escrow with valid parameters
- [ ] Attempt unauthorized actions (should fail)
- [ ] Test dual approval mechanism
- [ ] Verify correct fund distribution
- [ ] Test dispute filing and resolution
- [ ] Validate cancellation flow
- [ ] Check platform fee calculations
- [ ] Test edge cases (zero amounts, 100% splits)

