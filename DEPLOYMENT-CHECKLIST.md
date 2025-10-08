# SASC Contracts - Base Chain Deployment Checklist

## ✅ Pre-Deployment Checklist

### 1. Environment Setup
- [ ] Node.js and npm installed
- [ ] Git repository initialized
- [ ] `.env` file created (never commit this!)
- [ ] Private key added to `.env`
- [ ] Treasury wallet address configured
- [ ] Team wallet address configured
- [ ] BaseScan API key obtained

### 2. Funding
- [ ] Deployer wallet has sufficient ETH on Base Chain
  - Recommended: 0.1-0.2 ETH for all deployments
- [ ] Test on Base Sepolia first (get free testnet ETH)

### 3. Configuration Review
- [ ] Verify token supply (1 billion SASC)
- [ ] Verify presale allocations (50%, 15%, 10%, 15%, 10%)
- [ ] Verify presale prices ($0.01, $0.015, $0.02)
- [ ] Verify purchase limits per phase
- [ ] Verify vesting parameters (30-day cliff, 180-day duration)
- [ ] Verify dividend claim period (90 days)

## 🚀 Deployment Steps

### Step 1: Install Dependencies
```bash
cd contracts
npm install
```

### Step 2: Configure Environment
```bash
cp .env.example .env
nano .env  # Edit with your values
```

Required `.env` values:
```
PRIVATE_KEY=0x...
TREASURY_WALLET=0x...
TEAM_WALLET=0x...
BASESCAN_API_KEY=...
```

### Step 3: Compile Contracts
```bash
npx hardhat compile
```

Expected output: ✅ Compiled successfully

### Step 4: Deploy to Testnet (RECOMMENDED FIRST)
```bash
npx hardhat run deploy.js --network base-sepolia
```

### Step 5: Deploy to Mainnet
```bash
npx hardhat run deploy.js --network base-mainnet
```

### Step 6: Verify Contracts
```bash
# SASC Token
npx hardhat verify --network base-mainnet <SASC_TOKEN_ADDRESS> "<TREASURY>" "<TEAM>"

# Token Presale
npx hardhat verify --network base-mainnet <PRESALE_ADDRESS> "<SASC_TOKEN>" "<USDC>" "<TREASURY>" "<ETH_PRICE>"

# Dividend Distributor
npx hardhat verify --network base-mainnet <DISTRIBUTOR_ADDRESS> "<SASC_TOKEN>" "<USDC>"
```

## 📝 Post-Deployment

### 1. Save Contract Addresses
- [ ] Copy addresses from `deployment-addresses.json`
- [ ] Update frontend `.env` file:
  ```
  VITE_SASC_TOKEN_ADDRESS=0x...
  VITE_PRESALE_CONTRACT_ADDRESS=0x...
  VITE_DIVIDEND_DISTRIBUTOR_ADDRESS=0x...
  ```
- [ ] Backup addresses securely (multiple locations)

### 2. Update Frontend Code
- [ ] Update `src/contracts/SASCToken.ts` with new addresses
- [ ] Update `src/hooks/useContractInteraction.ts` with presale address
- [ ] Test frontend connection to contracts

### 3. Start Presale Phase 1 (Private Sale)
```javascript
const presale = await ethers.getContractAt("TokenPresale", PRESALE_ADDRESS);

// Start private sale for 30 days
const duration = 30 * 24 * 60 * 60; // 30 days in seconds
await presale.startPhase(1, duration);
```

### 4. Monitor Contracts
- [ ] Check BaseScan for contract creation
- [ ] Verify token supply on BaseScan
- [ ] Test small purchase (ETH and USDC)
- [ ] Monitor transaction logs
- [ ] Set up alerts for large transactions

## 🔄 Ongoing Operations

### Update ETH Price (Daily/Hourly)
```javascript
// Should be automated with Chainlink oracle
await presale.updateETHPrice(ethers.parseEther("2500")); // $2500 per ETH
```

### Advance to Next Phase
```javascript
// End current phase
await presale.endCurrentPhase();

// Start IDO (Phase 2)
await presale.startPhase(2, 14 * 24 * 60 * 60); // 14 days

// Later, start Public Sale (Phase 3)
await presale.startPhase(3, 30 * 24 * 60 * 60); // 30 days
```

### Quarterly Dividend Distribution

#### Create Snapshot
```javascript
const distributor = await ethers.getContractAt("DividendDistributor", DISTRIBUTOR_ADDRESS);

// Get all token holders (use Etherscan API or subgraph)
const holders = ["0x...", "0x...", ...];
const balances = [ethers.parseEther("1000"), ethers.parseEther("5000"), ...];

await distributor.createDividendPeriod("Q1 2026", holders, balances);
```

#### Deposit Dividends
```javascript
const ethDividends = ethers.parseEther("10"); // 10 ETH
const usdcDividends = 50000 * 10**6; // 50,000 USDC (6 decimals)

await distributor.depositDividends(usdcDividends, { value: ethDividends });
```

#### Finalize Period
```javascript
await distributor.finalizeDividendPeriod();
// Users can now claim their dividends!
```

## 🔒 Security Operations

### Emergency Pause
```javascript
// Pause presale
await presale.pause();

// Pause dividends
await distributor.pause();

// Pause token transfers
await sascToken.pause();
```

### Unpause
```javascript
await presale.unpause();
await distributor.unpause();
await sascToken.unpause();
```

## 📊 Important Addresses

### Base Mainnet
- **Chain ID**: 8453
- **RPC**: https://mainnet.base.org
- **Explorer**: https://basescan.org
- **USDC**: `0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913`

### Base Sepolia Testnet
- **Chain ID**: 84532
- **RPC**: https://sepolia.base.org
- **Explorer**: https://sepolia.basescan.org
- **Faucet**: https://www.coinbase.com/faucets/base-ethereum-goerli-faucet

## ⚠️ Security Warnings

1. **NEVER** share your private key
2. **NEVER** commit `.env` file to Git
3. **ALWAYS** test on testnet first
4. **ALWAYS** verify contracts on BaseScan
5. **BACKUP** all deployment addresses
6. **USE** hardware wallet for mainnet deployment
7. **GET** professional audit before launching
8. **MONITOR** contracts 24/7 after launch
9. **PREPARE** emergency response plan
10. **EDUCATE** team on security best practices

## 📞 Emergency Contacts

- Smart Contract Developer: [Your Contact]
- Security Team: security@saharasmartchain.com
- BaseScan Support: https://basescan.org/contactus
- Base Discord: https://discord.gg/buildonbase

## 🎯 Launch Day Timeline

**T-7 days**: Deploy to testnet, full testing
**T-3 days**: Get security audit (if needed)
**T-1 day**: Deploy to mainnet, verify contracts
**T-0 (Launch)**:
  - Start Private Sale Phase 1
  - Update frontend with contract addresses
  - Announce contract addresses publicly
  - Begin marketing campaign
  - Monitor contracts closely
  - Respond to community questions

**T+1 hour**: Check for any issues, be ready to pause if needed
**T+24 hours**: Review first day metrics, adjust if needed
**T+7 days**: Weekly report, prepare for next phase

---

**Good luck with your deployment! 🚀**
