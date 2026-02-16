require("@nomicfoundation/hardhat-toolbox");

/** @type import('hardhat/config').HardhatUserConfig */
module.exports = {
  solidity: {
    version: "0.8.20",
    settings: {
      viaIR: true,
      evmVersion: "berlin",  // Use Berlin EVM for maximum Besu compatibility
      optimizer: {
        enabled: true,
        runs: 50  // Low runs for smaller bytecode
      }
    }
  },
  
  networks: {
    // Local Hardhat network for fast testing
    hardhat: {
      chainId: 31337,
      allowUnlimitedContractSize: true  // Allow large contracts like Besu
    },
    
    // Your Besu network
    besu: {
      url: "http://localhost:8545",
      accounts: [
        // Pre-funded account from QBFTgenesis.json (Test.sol worked with this)
        "0xc87509a1c067bbde78beb793e6fa76530b6382a4c0241e5e4a9ec0a0f44dc0d3"
      ],
      chainId: 1337,
      timeout: 120000,
      allowUnlimitedContractSize: true
    }
  },
  
  paths: {
    sources: "./contracts",
    tests: "./test",
    cache: "./cache",
    artifacts: "./artifacts"
  }
};
