A blockchain-based platform for managing freelance jobs with a neutral, staked reviewer arbitration mechanism to resolve payment disputes fairly and transparently.

## Overview

This smart contract system enables freelancers and clients to engage in work agreements with built-in dispute resolution. Neutral arbitrators stake tokens to participate in the review process, earning fees for fair judgments while risking their stake for malicious behavior.

## Core Features

### Job Management
- Clients post jobs with escrow deposits
- Freelancers submit applications and work deliverables
- Automatic payment release upon client approval
- Built-in deadline enforcement

### Arbitration System
- Arbitrators stake STX tokens to gain review privileges
- Multi-arbitrator voting on disputes (minimum 3 reviewers)
- Evidence submission by both parties
- Weighted voting based on arbitrator reputation
- Slashing mechanism for malicious arbitrators

### Reputation Tracking
- Performance scores for freelancers, clients, and arbitrators
- Historical dispute outcomes
- Transparent feedback system

## Contract Architecture

### Data Structures

**Jobs**: Store job details, budget, deadline, status, and party addresses

**Disputes**: Track dispute information, evidence, voting status, and resolution

**Arbitrators**: Maintain stake amounts, reputation scores, and participation history

**Applications**: Record freelancer applications with proposals and rates

**Deliverables**: Store submitted work with timestamps and descriptions

### Key Functions

- `create-job`: Client posts a new job opportunity with escrow
- `apply-for-job`: Freelancer submits application
- `assign-job`: Client selects freelancer
- `submit-deliverable`: Freelancer provides completed work
- `approve-work`: Client releases payment
- `raise-dispute`: Either party challenges the outcome
- `register-arbitrator`: Stake tokens to become reviewer
- `vote-on-dispute`: Arbitrators cast weighted votes
- `finalize-dispute`: Execute resolution and distribute funds

## Usage

### For Clients

1. Create a job posting with budget and deadline
2. Review freelancer applications
3. Assign the job to selected freelancer
4. Review submitted deliverables
5. Approve work or raise a dispute if unsatisfied

### For Freelancers

1. Browse available jobs
2. Submit application with rate proposal
3. Complete assigned work
4. Submit deliverable before deadline
5. Receive payment or participate in dispute resolution

### For Arbitrators

1. Register with minimum stake requirement
2. Monitor active disputes
3. Review evidence from both parties
4. Cast informed votes on dispute outcomes
5. Earn fees for participation

## Configuration

- Minimum arbitrator stake: 1000 STX
- Arbitration fee: 5% of job value
- Minimum arbitrators per dispute: 3
- Dispute voting period: 144 blocks (~24 hours)

## Security Features

- Funds held in escrow until resolution
- Multi-signature arbitration prevents single-point manipulation
- Stake slashing deters dishonest arbitrators
- Time-locked operations prevent premature actions
- Reputation system encourages honest behavior

## Getting Started

```bash
# Check contract syntax
clarinet check

# Run test suite
npm test

# Deploy to testnet
clarinet deploy --testnet
```

## License

MIT
