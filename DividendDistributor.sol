// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/security/Pausable.sol";

/**
 * @title SASC Dividend Distributor
 * @notice Distributes quarterly dividends from solar energy revenue to SASC token holders
 * @dev Supports ETH and USDC dividend payments with snapshot-based distribution
 */
contract DividendDistributor is Ownable, ReentrancyGuard, Pausable {
    using SafeERC20 for IERC20;

    // SASC Token
    IERC20 public immutable sascToken;
    IERC20 public immutable usdcToken;

    // Dividend Configuration
    struct DividendPeriod {
        uint256 periodId;
        uint256 totalETHDividends;
        uint256 totalUSDCDividends;
        uint256 totalTokensEligible;
        uint256 snapshotTime;
        uint256 distributionStartTime;
        uint256 claimDeadline;
        bool finalized;
        string quarter; // e.g., "Q1 2025"
    }

    // Storage
    mapping(uint256 => DividendPeriod) public dividendPeriods;
    mapping(uint256 => mapping(address => uint256)) public holderBalanceSnapshot; // periodId => holder => balance
    mapping(uint256 => mapping(address => bool)) public hasClaimed; // periodId => holder => claimed

    uint256 public currentPeriodId = 0;
    uint256 public claimPeriodDuration = 90 days; // 3 months to claim

    // Solar production tracking (for transparency)
    struct SolarProduction {
        uint256 totalEnergyGenerated; // in kWh
        uint256 revenueGenerated; // in USD (18 decimals)
        uint256 timestamp;
        string location;
    }

    mapping(uint256 => SolarProduction) public solarProductionData;

    // Minimum holding requirement (anti-dump mechanism)
    uint256 public minimumHoldingPeriod = 30 days;
    mapping(address => uint256) public firstPurchaseTime;

    // Events
    event DividendPeriodCreated(
        uint256 indexed periodId,
        uint256 totalETH,
        uint256 totalUSDC,
        uint256 snapshotTime,
        string quarter
    );
    event DividendClaimed(
        address indexed holder,
        uint256 indexed periodId,
        uint256 ethAmount,
        uint256 usdcAmount
    );
    event SnapshotTaken(uint256 indexed periodId, uint256 totalTokensEligible);
    event SolarProductionRecorded(
        uint256 indexed periodId,
        uint256 energyGenerated,
        uint256 revenue,
        string location
    );
    event DividendDeposited(uint256 indexed periodId, uint256 ethAmount, uint256 usdcAmount);
    event UnclaimedDividendsRecovered(uint256 indexed periodId, uint256 ethAmount, uint256 usdcAmount);

    /**
     * @dev Constructor
     */
    constructor(address _sascToken, address _usdcToken) {
        require(_sascToken != address(0), "Invalid SASC token");
        require(_usdcToken != address(0), "Invalid USDC token");

        sascToken = IERC20(_sascToken);
        usdcToken = IERC20(_usdcToken);
    }

    /**
     * @dev Create new dividend period with snapshot
     */
    function createDividendPeriod(
        string memory quarter,
        address[] memory eligibleHolders,
        uint256[] memory holderBalances
    ) external onlyOwner {
        require(eligibleHolders.length == holderBalances.length, "Array length mismatch");

        currentPeriodId++;

        uint256 totalTokens = 0;
        for (uint256 i = 0; i < eligibleHolders.length; i++) {
            holderBalanceSnapshot[currentPeriodId][eligibleHolders[i]] = holderBalances[i];
            totalTokens += holderBalances[i];
        }

        dividendPeriods[currentPeriodId] = DividendPeriod({
            periodId: currentPeriodId,
            totalETHDividends: 0,
            totalUSDCDividends: 0,
            totalTokensEligible: totalTokens,
            snapshotTime: block.timestamp,
            distributionStartTime: 0,
            claimDeadline: 0,
            finalized: false,
            quarter: quarter
        });

        emit SnapshotTaken(currentPeriodId, totalTokens);
        emit DividendPeriodCreated(currentPeriodId, 0, 0, block.timestamp, quarter);
    }

    /**
     * @dev Deposit dividends for current period
     */
    function depositDividends(uint256 usdcAmount) external payable onlyOwner {
        require(currentPeriodId > 0, "No period created");

        DividendPeriod storage period = dividendPeriods[currentPeriodId];
        require(!period.finalized, "Period already finalized");

        if (msg.value > 0) {
            period.totalETHDividends += msg.value;
        }

        if (usdcAmount > 0) {
            usdcToken.safeTransferFrom(msg.sender, address(this), usdcAmount);
            period.totalUSDCDividends += usdcAmount;
        }

        emit DividendDeposited(currentPeriodId, msg.value, usdcAmount);
    }

    /**
     * @dev Finalize dividend period and open for claims
     */
    function finalizeDividendPeriod() external onlyOwner {
        require(currentPeriodId > 0, "No period created");

        DividendPeriod storage period = dividendPeriods[currentPeriodId];
        require(!period.finalized, "Already finalized");
        require(
            period.totalETHDividends > 0 || period.totalUSDCDividends > 0,
            "No dividends deposited"
        );

        period.finalized = true;
        period.distributionStartTime = block.timestamp;
        period.claimDeadline = block.timestamp + claimPeriodDuration;
    }

    /**
     * @dev Claim dividends for a specific period
     */
    function claimDividends(uint256 periodId) external nonReentrant whenNotPaused {
        require(periodId > 0 && periodId <= currentPeriodId, "Invalid period");

        DividendPeriod storage period = dividendPeriods[periodId];
        require(period.finalized, "Period not finalized");
        require(block.timestamp <= period.claimDeadline, "Claim period ended");
        require(!hasClaimed[periodId][msg.sender], "Already claimed");

        uint256 holderBalance = holderBalanceSnapshot[periodId][msg.sender];
        require(holderBalance > 0, "No balance in snapshot");

        // Check minimum holding period
        if (firstPurchaseTime[msg.sender] > 0) {
            require(
                period.snapshotTime >= firstPurchaseTime[msg.sender] + minimumHoldingPeriod,
                "Minimum holding period not met"
            );
        }

        // Calculate proportional dividends
        uint256 ethShare = 0;
        uint256 usdcShare = 0;

        if (period.totalETHDividends > 0) {
            ethShare = (period.totalETHDividends * holderBalance) / period.totalTokensEligible;
        }

        if (period.totalUSDCDividends > 0) {
            usdcShare = (period.totalUSDCDividends * holderBalance) / period.totalTokensEligible;
        }

        require(ethShare > 0 || usdcShare > 0, "No dividends to claim");

        // Mark as claimed
        hasClaimed[periodId][msg.sender] = true;

        // Transfer dividends
        if (ethShare > 0) {
            (bool success, ) = msg.sender.call{value: ethShare}("");
            require(success, "ETH transfer failed");
        }

        if (usdcShare > 0) {
            usdcToken.safeTransfer(msg.sender, usdcShare);
        }

        emit DividendClaimed(msg.sender, periodId, ethShare, usdcShare);
    }

    /**
     * @dev Claim multiple periods at once
     */
    function claimMultiplePeriods(uint256[] calldata periodIds) external nonReentrant whenNotPaused {
        for (uint256 i = 0; i < periodIds.length; i++) {
            uint256 periodId = periodIds[i];

            if (
                periodId > 0 &&
                periodId <= currentPeriodId &&
                dividendPeriods[periodId].finalized &&
                block.timestamp <= dividendPeriods[periodId].claimDeadline &&
                !hasClaimed[periodId][msg.sender] &&
                holderBalanceSnapshot[periodId][msg.sender] > 0
            ) {
                _claimDividendsInternal(periodId, msg.sender);
            }
        }
    }

    /**
     * @dev Internal claim function
     */
    function _claimDividendsInternal(uint256 periodId, address holder) private {
        DividendPeriod storage period = dividendPeriods[periodId];
        uint256 holderBalance = holderBalanceSnapshot[periodId][holder];

        uint256 ethShare = 0;
        uint256 usdcShare = 0;

        if (period.totalETHDividends > 0) {
            ethShare = (period.totalETHDividends * holderBalance) / period.totalTokensEligible;
        }

        if (period.totalUSDCDividends > 0) {
            usdcShare = (period.totalUSDCDividends * holderBalance) / period.totalTokensEligible;
        }

        if (ethShare > 0 || usdcShare > 0) {
            hasClaimed[periodId][holder] = true;

            if (ethShare > 0) {
                (bool success, ) = holder.call{value: ethShare}("");
                require(success, "ETH transfer failed");
            }

            if (usdcShare > 0) {
                usdcToken.safeTransfer(holder, usdcShare);
            }

            emit DividendClaimed(holder, periodId, ethShare, usdcShare);
        }
    }

    /**
     * @dev Record solar production data
     */
    function recordSolarProduction(
        uint256 periodId,
        uint256 energyGenerated,
        uint256 revenueGenerated,
        string memory location
    ) external onlyOwner {
        require(periodId > 0 && periodId <= currentPeriodId, "Invalid period");

        solarProductionData[periodId] = SolarProduction({
            totalEnergyGenerated: energyGenerated,
            revenueGenerated: revenueGenerated,
            timestamp: block.timestamp,
            location: location
        });

        emit SolarProductionRecorded(periodId, energyGenerated, revenueGenerated, location);
    }

    /**
     * @dev Calculate claimable dividends for a holder
     */
    function calculateClaimableDividends(address holder, uint256 periodId)
        external
        view
        returns (uint256 ethAmount, uint256 usdcAmount)
    {
        if (hasClaimed[periodId][holder]) {
            return (0, 0);
        }

        DividendPeriod memory period = dividendPeriods[periodId];
        uint256 holderBalance = holderBalanceSnapshot[periodId][holder];

        if (holderBalance == 0 || !period.finalized) {
            return (0, 0);
        }

        if (period.totalETHDividends > 0) {
            ethAmount = (period.totalETHDividends * holderBalance) / period.totalTokensEligible;
        }

        if (period.totalUSDCDividends > 0) {
            usdcAmount = (period.totalUSDCDividends * holderBalance) / period.totalTokensEligible;
        }

        return (ethAmount, usdcAmount);
    }

    /**
     * @dev Get all unclaimed periods for a holder
     */
    function getUnclaimedPeriods(address holder) external view returns (uint256[] memory) {
        uint256 count = 0;
        for (uint256 i = 1; i <= currentPeriodId; i++) {
            if (
                !hasClaimed[i][holder] &&
                holderBalanceSnapshot[i][holder] > 0 &&
                dividendPeriods[i].finalized &&
                block.timestamp <= dividendPeriods[i].claimDeadline
            ) {
                count++;
            }
        }

        uint256[] memory unclaimedPeriods = new uint256[](count);
        uint256 index = 0;

        for (uint256 i = 1; i <= currentPeriodId; i++) {
            if (
                !hasClaimed[i][holder] &&
                holderBalanceSnapshot[i][holder] > 0 &&
                dividendPeriods[i].finalized &&
                block.timestamp <= dividendPeriods[i].claimDeadline
            ) {
                unclaimedPeriods[index] = i;
                index++;
            }
        }

        return unclaimedPeriods;
    }

    /**
     * @dev Recover unclaimed dividends after deadline (only owner)
     */
    function recoverUnclaimedDividends(uint256 periodId) external onlyOwner {
        DividendPeriod memory period = dividendPeriods[periodId];
        require(period.finalized, "Period not finalized");
        require(block.timestamp > period.claimDeadline, "Claim period not ended");

        uint256 remainingETH = address(this).balance;
        uint256 remainingUSDC = usdcToken.balanceOf(address(this));

        if (remainingETH > 0) {
            (bool success, ) = owner().call{value: remainingETH}("");
            require(success, "ETH transfer failed");
        }

        if (remainingUSDC > 0) {
            usdcToken.safeTransfer(owner(), remainingUSDC);
        }

        emit UnclaimedDividendsRecovered(periodId, remainingETH, remainingUSDC);
    }

    /**
     * @dev Set first purchase time (called by token contract or presale)
     */
    function setFirstPurchaseTime(address holder) external onlyOwner {
        if (firstPurchaseTime[holder] == 0) {
            firstPurchaseTime[holder] = block.timestamp;
        }
    }

    /**
     * @dev Update claim period duration
     */
    function updateClaimPeriodDuration(uint256 newDuration) external onlyOwner {
        claimPeriodDuration = newDuration;
    }

    /**
     * @dev Update minimum holding period
     */
    function updateMinimumHoldingPeriod(uint256 newPeriod) external onlyOwner {
        minimumHoldingPeriod = newPeriod;
    }

    /**
     * @dev Pause dividend claims
     */
    function pause() external onlyOwner {
        _pause();
    }

    /**
     * @dev Unpause dividend claims
     */
    function unpause() external onlyOwner {
        _unpause();
    }

    /**
     * @dev Get dividend period details
     */
    function getDividendPeriodInfo(uint256 periodId)
        external
        view
        returns (
            string memory quarter,
            uint256 totalETH,
            uint256 totalUSDC,
            uint256 totalTokens,
            uint256 snapshotTime,
            uint256 claimDeadline,
            bool finalized
        )
    {
        DividendPeriod memory period = dividendPeriods[periodId];
        return (
            period.quarter,
            period.totalETHDividends,
            period.totalUSDCDividends,
            period.totalTokensEligible,
            period.snapshotTime,
            period.claimDeadline,
            period.finalized
        );
    }

    receive() external payable {
        // Accept ETH for dividend deposits
    }
}
