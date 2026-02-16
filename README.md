# UNDP Carbon Registry - Blockchain Migration Project

This repository contains a research and development project exploring the migration of UNDP's National Carbon Registry from Amazon QLDB to a blockchain-based architecture using Hyperledger Besu and Solidity smart contracts.

## Project Structure

### 📁 `Besu/`
Contains the Hyperledger Besu network setup with QBFT (Istanbul BFT) consensus mechanism.

**Network setup template source:** [Hyperledger Besu Documentation](https://lf-hyperledger.atlassian.net/wiki/spaces/BESU/overview) - The network configuration was adapted from the official Hyperledger Besu Developer Quickstart and modified to meet the specific requirements of this research project.

**Key components:**
- **4 Validator nodes** forming a permissioned blockchain network
- **RPC node** for external API access (port 8545)
- **Monitoring stack:** Quorum Explorer, Ethstats, Grafana, Prometheus, Loki
- **Network configuration:** Genesis file, static nodes, permissions config
- **Docker Compose** setup for easy deployment

**Quick start:**
```bash
cd Besu/iob-besu-workshop
./run.sh
```

See `Besu/iob-besu-workshop/README.md` for details.

---

### 📁 `smart_contracts/`
Contains Solidity smart contracts developed to replace Amazon QLDB functionality, created as part of a university research module (Praxismodul).

**Purpose:** Migrate QLDB's centralized ledger to decentralized smart contracts on Hyperledger Besu.

**Key contracts:**
- **CompanyRegistry.sol** - Company entity management
- **ProgrammeRegistry.sol** - Programme and project management
- **CreditManagement.sol** - Credit lifecycle (issuance, transfer, retirement)
- **ProjectLifecycleSlim.sol** - Project workflow state machine (Legacy + SLCF paths)
- **EventLogger.sol** - QLDB-compatible event emission
- **TransactionProcessor.sol** - Central orchestration and routing
- **AccessControl.sol** - Role-based access control (RBAC)
- **ValidationRules.sol** - Business logic validation

**Deployment:**
```bash
cd smart_contracts
npm install
npm run compile
npx hardhat run scripts/deploy.js --network besu
```

See `smart_contracts/README.md` for details.

---

### 📁 `undp-carbon-registry/`
Contains the original UNDP National Carbon Registry codebase, unchanged from the official UNDP GitHub repository.

**Source:** [https://github.com/undp/undp-national-carbon-registry](https://github.com/undp/undp-national-carbon-registry)

**Purpose:** Reference implementation using Amazon QLDB as the ledger database.

**Architecture:**
- **Backend:** NestJS microservices (National API, Analytics API, Replicator)
- **Frontend:** React web application
- **Database:** PostgreSQL (operational) + Amazon QLDB (ledger)
- **Tech Stack:** TypeScript, Docker, AWS Lambda (serverless option)

This folder serves as the baseline for comparison and migration analysis.

---

## Project Goal

Replace QLDB's centralized ledger with Hyperledger Besu smart contracts while maintaining:
- ✅ Data integrity and immutability
- ✅ UNDP business logic and workflows
- ✅ API compatibility with existing backend
- ✅ Event-driven architecture for backend synchronization

## Technology Stack

| Layer | Technology |
|-------|------------|
| **Blockchain** | Hyperledger Besu 24.x |
| **Consensus** | QBFT (Quorum Byzantine Fault Tolerance) |
| **Smart Contracts** | Solidity 0.8.20 |
| **Development** | Hardhat, ethers.js |
| **Backend** | NestJS, TypeScript |
| **Frontend** | React, TypeScript |
| **Database** | PostgreSQL |
| **Deployment** | Docker, Docker Compose |

## Quick Start

### 1. Start Besu Network
```bash
cd Besu/iob-besu-workshop
./run.sh
```

### 2. Deploy Smart Contracts
```bash
cd smart_contracts
npm install
npx hardhat run scripts/deploy.js --network besu
```

### 3. Access Monitoring Tools
- **Quorum Explorer:** http://localhost:25000
- **Ethstats:** http://localhost:3002
- **Grafana:** http://localhost:3000

## Research Context

This project was developed as part of a Praxismodul (practical internship module) investigating blockchain alternatives to centralized ledger databases for carbon credit registries. The research explores:

- QLDB-to-Solidity data model mapping
- Smart contract architecture patterns for complex workflows
- Gas optimization techniques for Besu
- Event-driven synchronization between blockchain and backend
- Role-based access control in decentralized systems


For the original UNDP Carbon Registry, visit: https://github.com/undp/undp-national-carbon-registry
