import hardhat from "hardhat";
const { ethers, network } = hardhat;
import fs from "fs";
import path from "path";
import { fileURLToPath } from "url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

async function main() {
  console.log("\n Deploying LandRegistry to:", network.name);

  const [deployer] = await ethers.getSigners();
  console.log("Deployer address :", deployer.address);

  const balance = await ethers.provider.getBalance(deployer.address);
  console.log("Deployer balance :", ethers.formatEther(balance), "MATIC\n");

  const LandRegistry = await ethers.getContractFactory("LandRegistry");
  console.log("Deploying contract...");
  const landRegistry = await LandRegistry.deploy();
  await landRegistry.waitForDeployment();

  const address = await landRegistry.getAddress();
  console.log("\n Contract deployed to:", address);
  console.log("Tx hash :", landRegistry.deploymentTransaction().hash);

  const deployInfo = {
    network: network.name,
    contractAddress: address,
    deployer: deployer.address,
    deployedAt: new Date().toISOString(),
    txHash: landRegistry.deploymentTransaction().hash,
  };

  const outPath = path.join(__dirname, "../frontend/deployment.json");
  fs.writeFileSync(outPath, JSON.stringify(deployInfo, null, 2));

  console.log("\n Paste this into frontend/index.html:");
  console.log('   CONTRACT_ADDRESS = "' + address + '"');
}

main()
  .then(() => process.exit(0))
  .catch((err) => {
    console.error("Deployment failed:", err);
    process.exit(1);
  });
