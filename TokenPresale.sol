// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/security/Pausable.sol";

/**
 * @title SASC Token Presale Contract
 * @notice Multi-phase presale (Private, IDO, Public) with ETH and USDC support
 * @dev Implements three sale phases with different pricing and caps
 */
contract TokenPresale is Ownable, ReentrancyGuard, Pausable {
    using SafeERC20 for IERC20;

    // Token and payment contracts
    IERC20 public immutable sascToken;
    IERC20 public immutable usdcToken;

    // Sale Phases
    enum Phase { NOT_STARTED, PRIVATE, IDO, PUBLIC, ENDED }
    Phase public currentPhase = Phase.NOT_STARTED;

    // Phase Configuration
    struct PhaseConfig {
        uint256 tokenPrice; // Price in USD (18 decimals)
        uint256 minPurchase; // Minimum purchase in USD
        uint256 maxPurchase; // Maximum purchase per wallet in USD
        uint256 totalCap; // Total tokens available for this phase
        uint256 tokensSold; // Tokens sold in this phase
        uint256 startTime;
        uint256 endTime;
        bool active;
    }

    mapping(Phase => PhaseConfig) public phaseConfigs;

    // Purchase tracking
    mapping(address => mapping(Phase => uint256)) public userPurchases; // User => Phase => Amount in USD
    mapping(address => uint256) public totalTokensPurchased; // User => Total SASC tokens

    // Wallets
    address public treasuryWallet;

    // ETH/USD Price Oracle (simplified - in production use Chainlink)
    uint256 public ethUsdPrice; // Price with 18 decimals (e.g., 2500 * 10**18)

    // Vesting (optional for early phases)
    bool public vestingEnabled = true;
    uint256 public vestingCliff = 30 days;
    uint256 public vestingDuration = 180 days;

    mapping(address => VestingInfo) public vestingSchedules;

    struct VestingInfo {
        uint256 totalTokens;
        uint256 releasedTokens;
        uint256 startTime;
    }

    // Events
    event PhaseStarted(Phase indexed phase, uint256 startTime);
    event PhaseEnded(Phase indexed phase, uint256 endTime);
    event TokensPurchased(
        address indexed buyer,
        Phase indexed phase,
        uint256 amountPaid,
        uint256 tokensReceived,
        address paymentToken
    );
    event TokensClaimed(address indexed user, uint256 amount);
    event ETHPriceUpdated(uint256 newPrice);
    event EmergencyWithdraw(address indexed token, uint256 amount);

    /**
     * @dev Constructor
     */
    constructor(
        address _sascToken,
        address _usdcToken,
        address _treasuryWallet,
        uint256 _initialEthPrice
    ) {
        require(_sascToken != address(0), "Invalid SASC token");
        require(_usdcToken != address(0), "Invalid USDC token");
        require(_treasuryWallet != address(0), "Invalid treasury");
        require(_initialEthPrice > 0, "Invalid ETH price");

        sascToken = IERC20(_sascToken);
        usdcToken = IERC20(_usdcToken);
        treasuryWallet = _treasuryWallet;
        ethUsdPrice = _initialEthPrice;

        _initializePhases();
    }

    /**
     * @dev Initialize sale phases with default configurations
     */
    function _initializePhases() private {
        // Private Sale: $0.01 per token
        phaseConfigs[Phase.PRIVATE] = PhaseConfig({
            tokenPrice: 0.01 * 10**18, // $0.01
            minPurchase: 1000 * 10**18, // $1,000 min
            maxPurchase: 100000 * 10**18, // $100,000 max
            totalCap: 200_000_000 * 10**18, // 200M tokens
            tokensSold: 0,
            startTime: 0,
            endTime: 0,
            active: false
        });

        // IDO: $0.015 per token
        phaseConfigs[Phase.IDO] = PhaseConfig({
            tokenPrice: 0.015 * 10**18, // $0.015
            minPurchase: 100 * 10**18, // $100 min
            maxPurchase: 50000 * 10**18, // $50,000 max
            totalCap: 150_000_000 * 10**18, // 150M tokens
            tokensSold: 0,
            startTime: 0,
            endTime: 0,
            active: false
        });

        // Public Sale: $0.02 per token
        phaseConfigs[Phase.PUBLIC] = PhaseConfig({
            tokenPrice: 0.02 * 10**18, // $0.02
            minPurchase: 50 * 10**18, // $50 min
            maxPurchase: 25000 * 10**18, // $25,000 max
            totalCap: 150_000_000 * 10**18, // 150M tokens
            tokensSold: 0,
            startTime: 0,
            endTime: 0,
            active: false
        });
    }

    /**
     * @dev Start a sale phase
     */
    function startPhase(Phase phase, uint256 duration) external onlyOwner {
        require(phase != Phase.NOT_STARTED && phase != Phase.ENDED, "Invalid phase");
        require(!phaseConfigs[phase].active, "Phase already active");
        require(currentPhase == Phase.NOT_STARTED || currentPhase < phase, "Cannot start previous phase");

        PhaseConfig storage config = phaseConfigs[phase];
        config.startTime = block.timestamp;
        config.endTime = block.timestamp + duration;
        config.active = true;

        currentPhase = phase;

        emit PhaseStarted(phase, block.timestamp);
    }

    /**
     * @dev End current sale phase
     */
    function endCurrentPhase() external onlyOwner {
        require(currentPhase != Phase.NOT_STARTED && currentPhase != Phase.ENDED, "No active phase");

        PhaseConfig storage config = phaseConfigs[currentPhase];
        config.active = false;
        config.endTime = block.timestamp;

        emit PhaseEnded(currentPhase, block.timestamp);
    }

    /**
     * @dev Buy tokens with ETH
     */
    function buyWithETH() external payable nonReentrant whenNotPaused {
        require(msg.value > 0, "ETH amount must be > 0");
        require(phaseConfigs[currentPhase].active, "No active phase");

        uint256 usdAmount = (msg.value * ethUsdPrice) / 10**18;
        uint256 tokensToReceive = _calculateTokenAmount(usdAmount);

        _processPurchase(msg.sender, usdAmount, tokensToReceive);

        // Transfer ETH to treasury
        (bool success, ) = treasuryWallet.call{value: msg.value}("");
        require(success, "ETH transfer failed");

        emit TokensPurchased(msg.sender, currentPhase, msg.value, tokensToReceive, address(0));
    }

    /**
     * @dev Buy tokens with USDC
     */
    function buyWithUSDC(uint256 usdcAmount) external nonReentrant whenNotPaused {
        require(usdcAmount > 0, "USDC amount must be > 0");
        require(phaseConfigs[currentPhase].active, "No active phase");

        // USDC has 6 decimals, normalize to 18
        uint256 usdAmount = usdcAmount * 10**12;
        uint256 tokensToReceive = _calculateTokenAmount(usdAmount);

        _processPurchase(msg.sender, usdAmount, tokensToReceive);

        // Transfer USDC from buyer to treasury
        usdcToken.safeTransferFrom(msg.sender, treasuryWallet, usdcAmount);

        emit TokensPurchased(msg.sender, currentPhase, usdcAmount, tokensToReceive, address(usdcToken));
    }

    /**
     * @dev Calculate token amount based on USD value
     */
    function _calculateTokenAmount(uint256 usdAmount) private view returns (uint256) {
        PhaseConfig memory config = phaseConfigs[currentPhase];
        return (usdAmount * 10**18) / config.tokenPrice;
    }

    /**
     * @dev Process purchase (validation and tracking)
     */
    function _processPurchase(address buyer, uint256 usdAmount, uint256 tokenAmount) private {
        PhaseConfig storage config = phaseConfigs[currentPhase];

        // Validations
        require(usdAmount >= config.minPurchase, "Below minimum purchase");
        require(
            userPurchases[buyer][currentPhase] + usdAmount <= config.maxPurchase,
            "Exceeds maximum purchase"
        );
        require(
            config.tokensSold + tokenAmount <= config.totalCap,
            "Exceeds phase cap"
        );
        require(block.timestamp <= config.endTime, "Phase ended");

        // Update tracking
        config.tokensSold += tokenAmount;
        userPurchases[buyer][currentPhase] += usdAmount;
        totalTokensPurchased[buyer] += tokenAmount;

        // Handle vesting or direct transfer
        if (vestingEnabled && (currentPhase == Phase.PRIVATE || currentPhase == Phase.IDO)) {
            _createVestingSchedule(buyer, tokenAmount);
        } else {
            // Direct transfer for public sale or if vesting disabled
            sascToken.safeTransfer(buyer, tokenAmount);
        }
    }

    /**
     * @dev Create vesting schedule for user
     */
    function _createVestingSchedule(address user, uint256 amount) private {
        if (vestingSchedules[user].totalTokens == 0) {
            vestingSchedules[user] = VestingInfo({
                totalTokens: amount,
                releasedTokens: 0,
                startTime: block.timestamp
            });
        } else {
            vestingSchedules[user].totalTokens += amount;
        }
    }

    /**
     * @dev Claim vested tokens
     */
    function claimVestedTokens() external nonReentrant {
        VestingInfo storage vesting = vestingSchedules[msg.sender];
        require(vesting.totalTokens > 0, "No vesting schedule");

        uint256 vestedAmount = calculateVestedAmount(msg.sender);
        uint256 claimableAmount = vestedAmount - vesting.releasedTokens;

        require(claimableAmount > 0, "No tokens to claim");

        vesting.releasedTokens += claimableAmount;
        sascToken.safeTransfer(msg.sender, claimableAmount);

        emit TokensClaimed(msg.sender, claimableAmount);
    }

    /**
     * @dev Calculate vested amount for user
     */
    function calculateVestedAmount(address user) public view returns (uint256) {
        VestingInfo memory vesting = vestingSchedules[user];

        if (vesting.totalTokens == 0) return 0;

        uint256 elapsedTime = block.timestamp - vesting.startTime;

        if (elapsedTime < vestingCliff) {
            return 0;
        }

        if (elapsedTime >= vestingDuration) {
            return vesting.totalTokens;
        }

        return (vesting.totalTokens * elapsedTime) / vestingDuration;
    }

    /**
     * @dev Update ETH/USD price (only owner, should use Chainlink in production)
     */
    function updateETHPrice(uint256 newPrice) external onlyOwner {
        require(newPrice > 0, "Invalid price");
        ethUsdPrice = newPrice;
        emit ETHPriceUpdated(newPrice);
    }

    /**
     * @dev Update phase configuration (only before phase starts)
     */
    function updatePhaseConfig(
        Phase phase,
        uint256 tokenPrice,
        uint256 minPurchase,
        uint256 maxPurchase,
        uint256 totalCap
    ) external onlyOwner {
        require(!phaseConfigs[phase].active, "Phase is active");

        PhaseConfig storage config = phaseConfigs[phase];
        config.tokenPrice = tokenPrice;
        config.minPurchase = minPurchase;
        config.maxPurchase = maxPurchase;
        config.totalCap = totalCap;
    }

    /**
     * @dev Toggle vesting
     */
    function setVestingEnabled(bool enabled) external onlyOwner {
        vestingEnabled = enabled;
    }

    /**
     * @dev Update vesting parameters
     */
    function updateVestingParams(uint256 cliff, uint256 duration) external onlyOwner {
        vestingCliff = cliff;
        vestingDuration = duration;
    }

    /**
     * @dev Pause contract
     */
    function pause() external onlyOwner {
        _pause();
    }

    /**
     * @dev Unpause contract
     */
    function unpause() external onlyOwner {
        _unpause();
    }

    /**
     * @dev Emergency withdraw tokens (only owner)
     */
    function emergencyWithdraw(address token, uint256 amount) external onlyOwner {
        IERC20(token).safeTransfer(owner(), amount);
        emit EmergencyWithdraw(token, amount);
    }

    /**
     * @dev Emergency withdraw ETH (only owner)
     */
    function emergencyWithdrawETH() external onlyOwner {
        (bool success, ) = owner().call{value: address(this).balance}("");
        require(success, "ETH transfer failed");
    }

    /**
     * @dev Get current phase info
     */
    function getCurrentPhaseInfo() external view returns (
        Phase phase,
        uint256 tokenPrice,
        uint256 tokensSold,
        uint256 totalCap,
        uint256 startTime,
        uint256 endTime,
        bool active
    ) {
        PhaseConfig memory config = phaseConfigs[currentPhase];
        return (
            currentPhase,
            config.tokenPrice,
            config.tokensSold,
            config.totalCap,
            config.startTime,
            config.endTime,
            config.active
        );
    }

    /**
     * @dev Get user purchase info
     */
    function getUserPurchaseInfo(address user) external view returns (
        uint256 totalTokens,
        uint256 privatePhaseUSD,
        uint256 idoPhaseUSD,
        uint256 publicPhaseUSD,
        uint256 vestedTokens,
        uint256 claimableTokens
    ) {
        return (
            totalTokensPurchased[user],
            userPurchases[user][Phase.PRIVATE],
            userPurchases[user][Phase.IDO],
            userPurchases[user][Phase.PUBLIC],
            vestingSchedules[user].totalTokens,
            calculateVestedAmount(user) - vestingSchedules[user].releasedTokens
        );
    }

    receive() external payable {
        revert("Use buyWithETH function");
    }
}
