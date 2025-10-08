const hre = require("hardhat");
const { ethers } = require("hardhat");

async function main() {
  console.log("Starting SASC Smart Contracts Deployment on Base Chain...\n");

  const [deployer] = await ethers.getSigners();
  console.log("Deploying contracts with account:", deployer.address);
  console.log("Account balance:", ethers.formatEther(await ethers.provider.getBalance(deployer.address)), "ETH\n");

  // Configuration
  const TREASURY_WALLET = process.env.TREASURY_WALLET || deployer.address;
  const TEAM_WALLET = process.env.TEAM_WALLET || deployer.address;
  const USDC_ADDRESS = "0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913"; // USDC on Base Mainnet
  const INITIAL_ETH_PRICE = ethers.parseEther("2500"); // $2500 per ETH (adjust as needed)

  console.log("Configuration:");
  console.log("- Treasury Wallet:", TREASURY_WALLET);
  console.log("- Team Wallet:", TEAM_WALLET);
  console.log("- USDC Address:", USDC_ADDRESS);
  console.log("- Initial ETH Price:", ethers.formatEther(INITIAL_ETH_PRICE), "USD\n");

  // 1. Deploy SASC Token
  console.log("1. Deploying SASC Token...");
  const SASCToken = await ethers.getContractFactory("SASCToken");
  const sascToken = await SASCToken.deploy(TREASURY_WALLET, TEAM_WALLET);
  await sascToken.waitForDeployment();
  const sascTokenAddress = await sascToken.getAddress();
  console.log("✅ SASC Token deployed to:", sascTokenAddress, "\n");

  // 2. Deploy Token Presale
  console.log("2. Deploying Token Presale...");
  const TokenPresale = await ethers.getContractFactory("TokenPresale");
  const tokenPresale = await TokenPresale.deploy(
    sascTokenAddress,
    USDC_ADDRESS,
    TREASURY_WALLET,
    INITIAL_ETH_PRICE
  );
  await tokenPresale.waitForDeployment();
  const presaleAddress = await tokenPresale.getAddress();
  console.log("✅ Token Presale deployed to:", presaleAddress, "\n");

  // 3. Deploy Dividend Distributor
  console.log("3. Deploying Dividend Distributor...");
  const DividendDistributor = await ethers.getContractFactory("DividendDistributor");
  const dividendDistributor = await DividendDistributor.deploy(
    sascTokenAddress,
    USDC_ADDRESS
  );
  await dividendDistributor.waitForDeployment();
  const distributorAddress = await dividendDistributor.getAddress();
  console.log("✅ Dividend Distributor deployed to:", distributorAddress, "\n");

  // 4. Configure contracts
  console.log("4. Configuring contracts...");

  // Set presale contract on token
  console.log("- Setting presale contract on SASC Token...");
  let tx = await sascToken.setPresaleContract(presaleAddress);
  await tx.wait();
  console.log("✅ Presale contract set");

  // Set dividend distributor on token
  console.log("- Setting dividend distributor on SASC Token...");
  tx = await sascToken.setDividendDistributor(distributorAddress);
  await tx.wait();
  console.log("✅ Dividend distributor set\n");

  // Display deployment summary
  console.log("═══════════════════════════════════════════════════════════");
  console.log("           DEPLOYMENT COMPLETED SUCCESSFULLY");
  console.log("═══════════════════════════════════════════════════════════\n");

  console.log("📋 Contract Addresses:");
  console.log("─────────────────────────────────────────────────────────");
  console.log("SASC Token:           ", sascTokenAddress);
  console.log("Token Presale:        ", presaleAddress);
  console.log("Dividend Distributor: ", distributorAddress);
  console.log("─────────────────────────────────────────────────────────\n");

  console.log("📝 Next Steps:");
  console.log("─────────────────────────────────────────────────────────");
  console.log("1. Verify contracts on BaseScan:");
  console.log("   npx hardhat verify --network base-mainnet", sascTokenAddress, TREASURY_WALLET, TEAM_WALLET);
  console.log("   npx hardhat verify --network base-mainnet", presaleAddress, sascTokenAddress, USDC_ADDRESS, TREASURY_WALLET, INITIAL_ETH_PRICE);
  console.log("   npx hardhat verify --network base-mainnet", distributorAddress, sascTokenAddress, USDC_ADDRESS);
  console.log("\n2. Start the presale phases using TokenPresale.startPhase()");
  console.log("\n3. Update your frontend .env file with these addresses:");
  console.log("   VITE_SASC_TOKEN_ADDRESS=" + sascTokenAddress);
  console.log("   VITE_PRESALE_CONTRACT_ADDRESS=" + presaleAddress);
  console.log("   VITE_DIVIDEND_DISTRIBUTOR_ADDRESS=" + distributorAddress);
  console.log("─────────────────────────────────────────────────────────\n");

  // Save addresses to file
  const fs = require("fs");
  const addresses = {
    sascToken: sascTokenAddress,
    tokenPresale: presaleAddress,
    dividendDistributor: distributorAddress,
    network: hre.network.name,
    deployedAt: new Date().toISOString(),
  };

  fs.writeFileSync(
    "deployment-addresses.json",
    JSON.stringify(addresses, null, 2)
  );
  console.log("✅ Deployment addresses saved to deployment-addresses.json\n");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("❌ Deployment failed:", error);
    process.exit(1);
  });
