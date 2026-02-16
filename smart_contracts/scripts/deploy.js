const hre = require("hardhat");

/**
 * Deployment Script for UNDP Carbon Registry Smart Contracts
 * 
 * Deploys split contracts to stay under Besu's 24KB limit.
 * 
 * Deployment Order:
 * 1. CompanyRegistry (Company management - split from CarbonRegistryCore)
 * 2. ProgrammeRegistry (Programme/Project/SL - split from CarbonRegistryCore)
 * 3. CreditManagement
 * 4. ProjectLifecycle
 * 5. EventLogger
 * 6. TransactionProcessor (orchestrates all above)
 * 
 * Usage:
 *   npx hardhat run scripts/deploy.js --network besu
 *   npx hardhat run scripts/deploy.js --network hardhat
 */

async function main() {
  console.log("\n" + "=".repeat(70));
  console.log("  UNDP Carbon Registry - Smart Contract Deployment");
  console.log("=".repeat(70));
  
  const network = hre.network.name;
  const [deployer] = await hre.ethers.getSigners();
  const deployerAddress = await deployer.getAddress();
  const balance = await hre.ethers.provider.getBalance(deployerAddress);
  
  console.log(`\n📡 Network: ${network}`);
  console.log(`👤 Deployer: ${deployerAddress}`);
  console.log(`💰 Balance: ${hre.ethers.formatEther(balance)} ETH`);
  console.log("\n" + "-".repeat(70));
  
  const deployedAddresses = {};
  
  // Helper function to deploy contract
  async function deployContract(name, Factory) {
    console.log(`      Deploying ${name}...`);
    
    if (network === "besu") {
      // Bypass gas estimation for Besu
      const bytecode = Factory.bytecode;
      const tx = await deployer.sendTransaction({
        data: bytecode,
        gasLimit: 15000000n,  // 15M gas
        gasPrice: 0n
      });
      console.log(`      Tx: ${tx.hash}`);
      const receipt = await tx.wait();
      if (receipt.status === 0) {
        throw new Error(`${name} deployment reverted`);
      }
      console.log(`      ✅ ${name}: ${receipt.contractAddress}`);
      return Factory.attach(receipt.contractAddress);
    }
    
    const contract = await Factory.deploy();
    await contract.waitForDeployment();
    const address = await contract.getAddress();
    console.log(`      ✅ ${name}: ${address}`);
    return contract;
  }
  
  // =========================================================================
  // 1. Deploy CompanyRegistry (split from CarbonRegistryCore)
  // =========================================================================
  console.log("\n[1/6] CompanyRegistry");
  const CompanyRegistry = await hre.ethers.getContractFactory("CompanyRegistry");
  const companyRegistry = await deployContract("CompanyRegistry", CompanyRegistry);
  deployedAddresses.CompanyRegistry = await companyRegistry.getAddress();
  
  // =========================================================================
  // 2. Deploy ProgrammeRegistry (split from CarbonRegistryCore)
  // =========================================================================
  console.log("\n[2/6] ProgrammeRegistry");
  const ProgrammeRegistry = await hre.ethers.getContractFactory("ProgrammeRegistry");
  const programmeRegistry = await deployContract("ProgrammeRegistry", ProgrammeRegistry);
  deployedAddresses.ProgrammeRegistry = await programmeRegistry.getAddress();
  
  // Link ProgrammeRegistry to CompanyRegistry
  console.log("      Linking to CompanyRegistry...");
  const linkOpts = network === "besu" ? { gasLimit: 100000n, gasPrice: 0n } : {};
  const linkTx = await programmeRegistry.setCompanyRegistry(
    deployedAddresses.CompanyRegistry,
    linkOpts
  );
  await linkTx.wait();
  console.log("      ✅ Linked!");
  
  // =========================================================================
  // 3. Deploy CreditManagement
  // =========================================================================
  console.log("\n[3/6] CreditManagement");
  const CreditManagement = await hre.ethers.getContractFactory("CreditManagement");
  const creditManagement = await deployContract("CreditManagement", CreditManagement);
  deployedAddresses.CreditManagement = await creditManagement.getAddress();
  
  // =========================================================================
  // 4. Deploy ProjectLifecycleSlim (slimmed version to fit 24KB limit)
  // =========================================================================
  console.log("\n[4/6] ProjectLifecycleSlim");
  const ProjectLifecycle = await hre.ethers.getContractFactory("ProjectLifecycleSlim");
  const projectLifecycle = await deployContract("ProjectLifecycleSlim", ProjectLifecycle);
  deployedAddresses.ProjectLifecycle = await projectLifecycle.getAddress();
  
  // =========================================================================
  // 5. Deploy EventLogger
  // =========================================================================
  console.log("\n[5/6] EventLogger");
  const EventLogger = await hre.ethers.getContractFactory("EventLogger");
  const eventLogger = await deployContract("EventLogger", EventLogger);
  deployedAddresses.EventLogger = await eventLogger.getAddress();
  
  // =========================================================================
  // 6. Deploy TransactionProcessor
  // =========================================================================
  console.log("\n[6/6] TransactionProcessor");
  const TransactionProcessor = await hre.ethers.getContractFactory("TransactionProcessor");
  const transactionProcessor = await deployContract("TransactionProcessor", TransactionProcessor);
  deployedAddresses.TransactionProcessor = await transactionProcessor.getAddress();
  
  // =========================================================================
  // Link Contracts Together
  // =========================================================================
  console.log("\n" + "-".repeat(70));
  console.log("\n🔗 Linking contracts together...");
  
  // Note: TransactionProcessor.initializeContracts expects the old CarbonRegistryCore
  // For now, we pass ProgrammeRegistry as it contains most programme/project functions
  // TODO: Update TransactionProcessor to work with split contracts
  console.log("   Calling TransactionProcessor.initializeContracts()...");
  const initOpts = network === "besu" ? { gasLimit: 500000n, gasPrice: 0n } : {};
  const initTx = await transactionProcessor.initializeContracts(
    deployedAddresses.ProgrammeRegistry,  // Using ProgrammeRegistry instead of CarbonRegistryCore
    deployedAddresses.CreditManagement,
    deployedAddresses.ProjectLifecycle,
    deployedAddresses.EventLogger,
    initOpts
  );
  await initTx.wait();
  console.log("   ✅ Contracts linked successfully!");
  
  // =========================================================================
  // Verify Initialization
  // =========================================================================
  console.log("\n🔍 Verifying initialization...");
  const isInitialized = await transactionProcessor.contractsInitialized();
  const addresses = await transactionProcessor.getContractAddresses();
  
  console.log(`   contractsInitialized: ${isInitialized}`);
  console.log(`   registryCore (ProgrammeRegistry): ${addresses[0]}`);
  console.log(`   creditManagement: ${addresses[1]}`);
  console.log(`   projectLifecycle: ${addresses[2]}`);
  console.log(`   eventLogger: ${addresses[3]}`);
  
  // =========================================================================
  // Check Roles
  // =========================================================================
  console.log("\n🔐 Checking deployer roles...");
  const ROOT_ROLE = await transactionProcessor.ROOT_ROLE();
  const hasRootRole = await transactionProcessor.hasRole(ROOT_ROLE, deployerAddress);
  console.log(`   Deployer has ROOT_ROLE: ${hasRootRole}`);
  
  // =========================================================================
  // Output Summary
  // =========================================================================
  console.log("\n" + "=".repeat(70));
  console.log("  DEPLOYMENT SUMMARY");
  console.log("=".repeat(70));
  console.log("\n📋 Deployed Contract Addresses:\n");
  
  Object.entries(deployedAddresses).forEach(([name, address]) => {
    console.log(`   ${name.padEnd(25)} ${address}`);
  });
  
  console.log("\n📄 JSON Format:\n");
  console.log(JSON.stringify(deployedAddresses, null, 2));
  
  // Save deployment info
  const fs = require("fs");
  const deploymentPath = `./deployments/${network}-${Date.now()}.json`;
  
  if (!fs.existsSync("./deployments")) {
    fs.mkdirSync("./deployments", { recursive: true });
  }
  
  const deploymentInfo = {
    network,
    deployer: deployerAddress,
    timestamp: new Date().toISOString(),
    contracts: deployedAddresses
  };
  
  fs.writeFileSync(deploymentPath, JSON.stringify(deploymentInfo, null, 2));
  console.log(`\n💾 Deployment info saved to: ${deploymentPath}`);
  
  fs.writeFileSync("./deployments/latest.json", JSON.stringify(deploymentInfo, null, 2));
  console.log(`💾 Latest deployment saved to: ./deployments/latest.json`);
  
  console.log("\n" + "=".repeat(70));
  console.log("  ✅ DEPLOYMENT COMPLETE!");
  console.log("=".repeat(70));
  
  console.log("\n📌 Next Steps:");
  console.log("   1. Register companies using CompanyRegistry.createCompany()");
  console.log("   2. Create programmes using ProgrammeRegistry.createProgramme()");
  console.log("   3. Grant additional roles as needed");
  console.log("\n");
  
  return deployedAddresses;
}

module.exports = { main };

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("\n❌ Deployment failed!");
    console.error(error);
    process.exit(1);
  });
