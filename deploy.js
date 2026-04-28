const { ethers, network } = require("hardhat");
const fs = require("fs");
const path = require("path");

async function main() {
  console.log("\n🚀 Deploying LandRegistry to:", network.name);
  console.log("─".repeat(50));

  const [deployer] = await ethers.getSigners();
  console.log("Deployer address :", deployer.address);

  const balance = await ethers.provider.getBalance(deployer.address);
  console.log("Deployer balance :", ethers.formatEther(balance), "ETH/MATIC\n");

  // Deploy
  const LandRegistry = await ethers.getContractFactory("LandRegistry");
  console.log("Deploying contract...");
  const landRegistry = await LandRegistry.deploy();
  await landRegistry.waitForDeployment();

  const address = await landRegistry.getAddress();
  console.log("\n✅ LandRegistry deployed to:", address);
  console.log("Transaction hash    :", landRegistry.deploymentTransaction().hash);

  // Save deployment info
  const deployInfo = {
    network: network.name,
    chainId: network.config.chainId,
    contractAddress: 0xfE847a37D5c0b6665643f957cC852492b27D1603,
    deployer: deployer.address,
    deployedAt: new Date().toISOString(),
    txHash: landRegistry.deploymentTransaction().hash,
    abi: JSON.parse(
      fs.readFileSync(
        path.join(__dirname, "../artifacts/contracts/LandRegistry.sol/LandRegistry.json"),
        "utf8"
      )
    ).abi
  };

  const outPath = path.join(__dirname, "../frontend/deployment.json");
  fs.writeFileSync(outPath, JSON.stringify(deployInfo, null, 2));
  console.log("\n📄 Deployment info saved to frontend/deployment.json");

  // Verify instructions
  if (network.name !== "localhost" && network.name !== "hardhat") {
    console.log("\n📋 To verify on block explorer, run:");
    console.log(`   npx hardhat verify --network ${network.name} ${address}`);
  }

  console.log("\n─".repeat(50));
  console.log("📌 Add to your .env file:");
  console.log(`   VITE_CONTRACT_ADDRESS=${address}`);
  console.log(`   VITE_CHAIN_ID=${network.config.chainId || 31337}`);
  console.log("─".repeat(50));
}

main()
  .then(() => process.exit(0))
  .catch((err) => {
    console.error("❌ Deployment failed:", err);
    process.exit(1);
  });
