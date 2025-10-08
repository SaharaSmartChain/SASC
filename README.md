# SASC Smart Contracts

Complete suite of Solidity smart contracts for the Sahara Smart Chain (SASC) token ecosystem on Base Chain.

## 📋 Contracts Overview

### 1. **SASCToken.sol** - Main Token Contract
- **Standard**: ERC20 with extensions (Burnable, Pausable)
- **Total Supply**: 1 billion tokens
- **Features**:
  - Vesting schedules for team/advisors
  - Token allocation management (50% presale, 15% liquidity, 10% team, 15% ecosystem, 10% reserve)
  - Pausable transfers for security
  - Burnable tokens for deflationary mechanics
  - Integration with presale and dividend distributor

### 2. **TokenPresale.sol** - Multi-Phase Token Sale
- **Phases**: Private Sale → IDO → Public Sale
- **Payment Methods**: ETH and USDC
- **Features**:
  - Phase-based pricing (Private: $0.01, IDO: $0.015, Public: $0.02)
  - Purchase limits per phase (min/max)
  - Optional vesting for early investors (30-day cliff, 180-day duration)
  - Real-time ETH price updates
  - Emergency pause functionality
  - Purchase tracking per user per phase

### 3. **DividendDistributor.sol** - Quarterly Revenue Sharing
- **Dividend Types**: ETH and USDC
- **Features**:
  - Snapshot-based distribution (quarterly)
  - 90-day claim period per dividend cycle
  - Minimum 30-day holding requirement (anti-dump)
  - Solar production data recording for transparency
  - Batch claim for multiple periods
  - Unclaimed dividend recovery after deadline

## 🚀 Deployment Instructions

### Prerequisites

1. Install dependencies:
```bash
cd contracts
npm install
```

2. Configure environment:
```bash
cp .env.example .env
# Edit .env with your private key and wallet addresses
```

3. Get Base Mainnet ETH:
- Bridge ETH to Base using [Base Bridge](https://bridge.base.org)
- Or get testnet ETH from [Base Sepolia Faucet](https://www.coinbase.com/faucets/base-ethereum-goerli-faucet)

### Deploy to Base Testnet (Sepolia)

```bash
npm run deploy:testnet
```

### Deploy to Base Mainnet

```bash
npm run deploy:mainnet
```

### Verify Contracts on BaseScan

After deployment, verify contracts:

```bash
npx hardhat verify --network base-mainnet <CONTRACT_ADDRESS> <CONSTRUCTOR_ARGS>
```

Example:
```bash
npx hardhat verify --network base-mainnet 0x123... "0xTreasury..." "0xTeam..."
```

## 📝 Contract Addresses

After deployment, addresses will be saved to `deployment-addresses.json`:

```json
{
  "sascToken": "0x...",
  "tokenPresale": "0x...",
  "dividendDistributor": "0x...",
  "network": "base-mainnet",
  "deployedAt": "2025-XX-XX..."
}
```

## 🔧 Post-Deployment Setup

### 1. Start Presale Phases

```javascript
// Connect to TokenPresale contract
const presale = await ethers.getContractAt("TokenPresale", PRESALE_ADDRESS);

// Start Private Sale (30 days)
await presale.startPhase(1, 30 * 24 * 60 * 60);

// After private sale ends, start IDO (14 days)
await presale.startPhase(2, 14 * 24 * 60 * 60);

// After IDO ends, start Public Sale (30 days)
await presale.startPhase(3, 30 * 24 * 60 * 60);
```

### 2. Update ETH Price (regularly)

```javascript
// Update ETH/USD price (should be automated with Chainlink oracle)
await presale.updateETHPrice(ethers.parseEther("2500")); // $2500 per ETH
```

### 3. Create Dividend Period

```javascript
const distributor = await ethers.getContractAt("DividendDistributor", DISTRIBUTOR_ADDRESS);

// Take snapshot of all token holders
const holders = [...]; // Array of holder addresses
const balances = [...]; // Array of holder balances

await distributor.createDividendPeriod("Q1 2025", holders, balances);

// Deposit dividends
await distributor.depositDividends(usdcAmount, { value: ethAmount });

// Finalize period to open claims
await distributor.finalizeDividendPeriod();
```

## 🔒 Security Features

- ✅ **ReentrancyGuard**: Protection against reentrancy attacks
- ✅ **Pausable**: Emergency pause functionality
- ✅ **Ownable**: Admin functions restricted to owner
- ✅ **SafeERC20**: Safe token transfers
- ✅ **OpenZeppelin Contracts**: Industry-standard implementations
- ✅ **Vesting**: Token locks for team/early investors
- ✅ **Purchase Limits**: Min/max caps per phase
- ✅ **Snapshot System**: Prevents dividend manipulation

## 📊 Token Economics

| Allocation | Amount | Percentage | Notes |
|------------|--------|------------|-------|
| Presale | 500M | 50% | Multi-phase sale |
| Liquidity | 150M | 15% | DEX liquidity |
| Team | 100M | 10% | Vested over time |
| Ecosystem | 150M | 15% | Development & partnerships |
| Reserve | 100M | 10% | Future use |
| **Total** | **1B** | **100%** | Maximum supply |

## 🌐 Base Chain Configuration

- **Chain ID**: 8453 (Mainnet), 84532 (Sepolia Testnet)
- **RPC**: https://mainnet.base.org
- **Block Explorer**: https://basescan.org
- **USDC Contract**: `0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913`

## 🧪 Testing

```bash
# Compile contracts
npm run compile

# Run tests
npm test

# Check coverage
npx hardhat coverage
```

## 📚 Additional Resources

- [Base Chain Documentation](https://docs.base.org)
- [OpenZeppelin Contracts](https://docs.openzeppelin.com/contracts)
- [Hardhat Documentation](https://hardhat.org/docs)
- [BaseScan](https://basescan.org)

## ⚠️ Important Notes

1. **Private Keys**: NEVER commit your `.env` file with real private keys
2. **Testnet First**: Always deploy and test on Base Sepolia before mainnet
3. **ETH Price Oracle**: Replace manual price updates with Chainlink oracle in production
4. **Audit**: Get contracts audited before mainnet deployment
5. **Gas Optimization**: Optimize for Base chain's low gas fees
6. **Backup**: Save deployment addresses and transaction hashes

## 🆘 Support

For issues or questions:
- Email: support@saharasmartchain.com
- Documentation: [SASC Docs]
- Contract Address Updates: Update in frontend `.env` file

## 📄 License

MIT License - See LICENSE file for details
