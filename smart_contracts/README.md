# Carbon Registry Smart Contracts

Smart contracts for the UNDP National Carbon Registry system on Hyperledger Besu.

## Overview

This project implements 100% feature parity with the existing QLDB ledger using Solidity smart contracts deployed on Hyperledger Besu.

## Architecture

### Core Contracts (8 files)

1. **Types.sol** - All enums and structs
2. **AccessControl.sol** - Role-based access control
3. **CarbonRegistryCore.sol** - Company, User, Project, Programme registries
4. **CreditManagement.sol** - Credit operations (ISSUE, TRANSFER, RETIRE, etc.)
5. **ProjectLifecycle.sol** - Project stages and state transitions
6. **TransactionProcessor.sol** - Routes all 44 transaction types
7. **ValidationRules.sol** - Business validation logic
8. **EventLogger.sol** - Audit trail events

## Project Structure

```
smart_contracts/
├── contracts/
│   ├── core/
│   │   ├── Types.sol
│   │   ├── AccessControl.sol
│   │   └── ValidationRules.sol
│   ├── registries/
│   │   ├── CarbonRegistryCore.sol
│   │   └── CreditManagement.sol
│   ├── lifecycle/
│   │   ├── ProjectLifecycle.sol
│   │   └── EventLogger.sol
│   └── transactions/
│       └── TransactionProcessor.sol
├── test/
│   ├── unit/
│   └── integration/
├── scripts/
│   └── deploy.js
└── docs/
```

## Setup

### Install Dependencies

```bash
npm install
```

### Compile Contracts

```bash
npm run compile
```

### Run Tests

```bash
npm test
```

### Deploy to Besu

```bash
# Make sure Besu network is running
cd ../Besu/iob-besu-workshop
./run.sh

# In another terminal
npm run deploy:besu
```

## Features

- ✅ All 6 QLDB tables represented
- ✅ All 44 transaction types
- ✅ All 23 project stages
- ✅ Complete business logic
- ✅ Comprehensive validation
- ✅ Full audit trail

## References

- Implementation Plan: `../Forschung/SMART_CONTRACT_IMPLEMENTATION_PLAN.md`
- QLDB Mapping: `../Forschung/QLDB_TO_SOLIDITY_MAPPING.md`
- Quick Start: `../Forschung/QUICK_START_GUIDE.md`

## License

MIT
