# Hyperledger Besu QBFT Network

## Quick Start

### Launch the network:
```bash
./run.sh
```

### Stop the network:
```bash
./stop.sh
```

### Remove all data and restart:
```bash
./remove.sh
./run.sh
```

## Monitoring Tools

- **Quorum Explorer:** http://localhost:25000
- **Ethstats:** http://localhost:3002
- **Grafana:** http://localhost:3000
- **Prometheus:** http://localhost:9090

## RPC Endpoint

- **JSON-RPC:** http://localhost:8545

## Network Details

- **Consensus:** QBFT (Istanbul BFT)
- **Validators:** 4 nodes
- **Chain ID:** 1337
