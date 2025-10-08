// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Burnable.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Pausable.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";

/**
 * @title SASC Token - Sahara Smart Chain Token
 * @notice ERC20 token for solar energy investment backed by real solar infrastructure
 * @dev Implements pausable, burnable features with dividend distribution support
 */
contract SASCToken is ERC20, ERC20Burnable, ERC20Pausable, Ownable, ReentrancyGuard {

    // Token Configuration
    uint256 public constant MAX_SUPPLY = 1_000_000_000 * 10**18; // 1 billion tokens
    uint256 public constant INITIAL_SUPPLY = 500_000_000 * 10**18; // 500M for presale

    // Addresses
    address public presaleContract;
    address public dividendDistributor;
    address public treasuryWallet;
    address public teamWallet;

    // Token Allocation Tracking
    uint256 public presaleAllocation = 500_000_000 * 10**18; // 50%
    uint256 public liquidityAllocation = 150_000_000 * 10**18; // 15%
    uint256 public teamAllocation = 100_000_000 * 10**18; // 10%
    uint256 public ecosystemAllocation = 150_000_000 * 10**18; // 15%
    uint256 public reserveAllocation = 100_000_000 * 10**18; // 10%

    // Vesting
    mapping(address => VestingSchedule) public vestingSchedules;

    struct VestingSchedule {
        uint256 totalAmount;
        uint256 releasedAmount;
        uint256 startTime;
        uint256 cliff;
        uint256 duration;
    }

    // Events
    event PresaleContractUpdated(address indexed oldContract, address indexed newContract);
    event DividendDistributorUpdated(address indexed oldDistributor, address indexed newDistributor);
    event VestingScheduleCreated(address indexed beneficiary, uint256 amount, uint256 duration);
    event TokensVested(address indexed beneficiary, uint256 amount);

    /**
     * @dev Constructor - Initializes SASC Token
     * @param _treasuryWallet Address for treasury allocation
     * @param _teamWallet Address for team allocation
     */
    constructor(
        address _treasuryWallet,
        address _teamWallet
    ) ERC20("Sahara Smart Chain Token", "SASC") {
        require(_treasuryWallet != address(0), "Invalid treasury wallet");
        require(_teamWallet != address(0), "Invalid team wallet");

        treasuryWallet = _treasuryWallet;
        teamWallet = _teamWallet;

        // Mint initial supply to contract for controlled distribution
        _mint(address(this), INITIAL_SUPPLY);
    }

    /**
     * @dev Set presale contract address (only owner)
     */
    function setPresaleContract(address _presaleContract) external onlyOwner {
        require(_presaleContract != address(0), "Invalid presale contract");
        address oldContract = presaleContract;
        presaleContract = _presaleContract;

        // Transfer presale allocation to presale contract
        if (presaleAllocation > 0) {
            _transfer(address(this), _presaleContract, presaleAllocation);
        }

        emit PresaleContractUpdated(oldContract, _presaleContract);
    }

    /**
     * @dev Set dividend distributor address (only owner)
     */
    function setDividendDistributor(address _dividendDistributor) external onlyOwner {
        require(_dividendDistributor != address(0), "Invalid dividend distributor");
        address oldDistributor = dividendDistributor;
        dividendDistributor = _dividendDistributor;
        emit DividendDistributorUpdated(oldDistributor, _dividendDistributor);
    }

    /**
     * @dev Create vesting schedule for team/advisors
     */
    function createVestingSchedule(
        address beneficiary,
        uint256 amount,
        uint256 cliff,
        uint256 duration
    ) external onlyOwner {
        require(beneficiary != address(0), "Invalid beneficiary");
        require(amount > 0, "Amount must be > 0");
        require(duration > 0, "Duration must be > 0");
        require(vestingSchedules[beneficiary].totalAmount == 0, "Vesting already exists");

        vestingSchedules[beneficiary] = VestingSchedule({
            totalAmount: amount,
            releasedAmount: 0,
            startTime: block.timestamp,
            cliff: cliff,
            duration: duration
        });

        emit VestingScheduleCreated(beneficiary, amount, duration);
    }

    /**
     * @dev Release vested tokens to beneficiary
     */
    function releaseVestedTokens() external nonReentrant {
        VestingSchedule storage schedule = vestingSchedules[msg.sender];
        require(schedule.totalAmount > 0, "No vesting schedule");

        uint256 vestedAmount = calculateVestedAmount(msg.sender);
        uint256 releasableAmount = vestedAmount - schedule.releasedAmount;

        require(releasableAmount > 0, "No tokens to release");

        schedule.releasedAmount += releasableAmount;
        _transfer(address(this), msg.sender, releasableAmount);

        emit TokensVested(msg.sender, releasableAmount);
    }

    /**
     * @dev Calculate vested amount for beneficiary
     */
    function calculateVestedAmount(address beneficiary) public view returns (uint256) {
        VestingSchedule memory schedule = vestingSchedules[beneficiary];

        if (block.timestamp < schedule.startTime + schedule.cliff) {
            return 0;
        }

        if (block.timestamp >= schedule.startTime + schedule.duration) {
            return schedule.totalAmount;
        }

        uint256 timeVested = block.timestamp - schedule.startTime;
        return (schedule.totalAmount * timeVested) / schedule.duration;
    }

    /**
     * @dev Allocate tokens to different wallets (only owner)
     */
    function allocateTokens() external onlyOwner {
        require(liquidityAllocation > 0, "Already allocated");

        // Transfer allocations
        _transfer(address(this), treasuryWallet, ecosystemAllocation + reserveAllocation);
        _transfer(address(this), address(this), teamAllocation); // Keep for vesting

        // Reset allocations
        liquidityAllocation = 0;
        ecosystemAllocation = 0;
        reserveAllocation = 0;
    }

    /**
     * @dev Pause token transfers (only owner)
     */
    function pause() external onlyOwner {
        _pause();
    }

    /**
     * @dev Unpause token transfers (only owner)
     */
    function unpause() external onlyOwner {
        _unpause();
    }

    /**
     * @dev Mint additional tokens (only owner, respects max supply)
     */
    function mint(address to, uint256 amount) external onlyOwner {
        require(totalSupply() + amount <= MAX_SUPPLY, "Exceeds max supply");
        _mint(to, amount);
    }

    /**
     * @dev Override required by Solidity for multiple inheritance
     */
    function _beforeTokenTransfer(
        address from,
        address to,
        uint256 amount
    ) internal override(ERC20, ERC20Pausable) {
        super._beforeTokenTransfer(from, to, amount);
    }

    /**
     * @dev Emergency token recovery (only owner)
     */
    function recoverERC20(address tokenAddress, uint256 tokenAmount) external onlyOwner {
        require(tokenAddress != address(this), "Cannot recover SASC");
        IERC20(tokenAddress).transfer(owner(), tokenAmount);
    }
}
