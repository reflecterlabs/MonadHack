// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";

import "./interfaces/ITwapOracle.sol";

/// @title PIDStablecoin
/// @notice A PID-controlled stablecoin with 1:1 USDC backing, automatic interest rate
///         adjustments via a P-controller, and Uniswap V4 TWAP oracle integration.
/// @dev Deploys on Base Sepolia. Collects a 0.1% protocol fee on deposits and withdrawals.
contract PIDStablecoin is ERC20, Ownable, ReentrancyGuard, Pausable {
    using SafeERC20 for IERC20;

    // ──────────────────────────────────────────────
    //  External contracts
    // ──────────────────────────────────────────────
    IERC20 public immutable usdc;
    ITwapOracle public immutable twapOracle;
    bytes32 public immutable poolId;
    uint256 public immutable decimalOffset;

    // ──────────────────────────────────────────────
    //  Controller state
    // ──────────────────────────────────────────────
    uint256 public targetPrice = 1e18; // $1.00 in 18-decimal representation
    uint256 public currentInterestRate = 5e16; // 5% annual base rate
    uint256 public lastControllerUpdate;

    // ──────────────────────────────────────────────
    //  Constants
    // ──────────────────────────────────────────────
    uint256 public constant KP = 1e15; // 0.001 proportional gain
    uint256 public constant PROTOCOL_FEE = 10; // 0.1% = 10 basis points
    uint256 public constant FEE_DENOMINATOR = 10_000;
    uint256 public constant UPDATE_INTERVAL = 4 hours;
    uint256 public constant MAX_DEVIATION = 2e16; // 2%
    uint32 public constant TWAP_WINDOW = 3600; // 1 hour
    uint256 public constant MIN_RATE = 0; // 0%
    uint256 public constant MAX_RATE = 2e17; // 20%
    uint256 public constant BASE_RATE = 5e16; // 5%

    // ──────────────────────────────────────────────
    //  Fee accounting
    // ──────────────────────────────────────────────
    address public feeRecipient;
    uint256 public collectedFees;

    // ──────────────────────────────────────────────
    //  Events
    // ──────────────────────────────────────────────
    event Deposit(address indexed user, uint256 usdcAmount, uint256 pidAmount, uint256 fee);
    event Withdrawal(address indexed user, uint256 pidAmount, uint256 usdcAmount, uint256 fee);
    event ControllerUpdate(uint256 newRate, uint256 marketPrice, uint256 targetPrice, int256 error);
    event FeesWithdrawn(address indexed recipient, uint256 amount);
    event FeeRecipientUpdated(address indexed oldRecipient, address indexed newRecipient);

    // ──────────────────────────────────────────────
    //  Constructor
    // ──────────────────────────────────────────────
    constructor(
        address _usdc,
        address _twapOracle,
        bytes32 _poolId,
        address _feeRecipient,
        address _initialOwner,
        uint8 _usdcDecimals
    ) ERC20("PID Stablecoin", "PID") Ownable(_initialOwner) {
        require(_usdc != address(0), "Invalid USDC address");
        require(_twapOracle != address(0), "Invalid TWAP oracle address");
        require(_feeRecipient != address(0), "Invalid fee recipient");
        require(_usdcDecimals <= 18, "Invalid USDC decimals");

        usdc = IERC20(_usdc);
        twapOracle = ITwapOracle(_twapOracle);
        poolId = _poolId;
        feeRecipient = _feeRecipient;
        decimalOffset = 10 ** (18 - _usdcDecimals);
        lastControllerUpdate = block.timestamp;
    }

    // ──────────────────────────────────────────────
    //  Modifiers
    // ──────────────────────────────────────────────

    /// @dev Automatically triggers a controller update when conditions are met.
    modifier autoUpdate() {
        if (shouldUpdate()) {
            _updateController();
        }
        _;
    }

    // ──────────────────────────────────────────────
    //  Core: Deposit & Withdraw
    // ──────────────────────────────────────────────

    /// @notice Deposit USDC and mint PID tokens 1:1 (minus 0.1% fee).
    /// @param usdcAmount Amount of USDC to deposit (in USDC decimals).
    function deposit(uint256 usdcAmount) external nonReentrant whenNotPaused autoUpdate {
        require(usdcAmount > 0, "Amount must be > 0");

        uint256 fee = (usdcAmount * PROTOCOL_FEE) / FEE_DENOMINATOR;
        uint256 netAmount = usdcAmount - fee;

        usdc.safeTransferFrom(msg.sender, address(this), usdcAmount);

        collectedFees += fee;

        uint256 pidToMint = netAmount * decimalOffset;
        _mint(msg.sender, pidToMint);

        emit Deposit(msg.sender, usdcAmount, pidToMint, fee);
    }

    /// @notice Burn PID tokens and withdraw USDC 1:1 (minus 0.1% fee).
    /// @param pidAmount Amount of PID tokens to burn.
    function withdraw(uint256 pidAmount) external nonReentrant whenNotPaused autoUpdate {
        require(pidAmount > 0, "Amount must be > 0");
        require(balanceOf(msg.sender) >= pidAmount, "Insufficient PID balance");

        uint256 usdcAmount = pidAmount / decimalOffset;
        uint256 fee = (usdcAmount * PROTOCOL_FEE) / FEE_DENOMINATOR;
        uint256 netWithdrawal = usdcAmount - fee;

        uint256 availableReserves = usdc.balanceOf(address(this)) - collectedFees;
        require(availableReserves >= netWithdrawal, "Insufficient USDC reserves");

        _burn(msg.sender, pidAmount);

        collectedFees += fee;

        usdc.safeTransfer(msg.sender, netWithdrawal);

        emit Withdrawal(msg.sender, pidAmount, netWithdrawal, fee);
    }

    // ──────────────────────────────────────────────
    //  P-Controller
    // ──────────────────────────────────────────────

    /// @notice Check whether the controller should be updated.
    function shouldUpdate() public view returns (bool) {
        if (block.timestamp - lastControllerUpdate >= UPDATE_INTERVAL) {
            return true;
        }
        uint256 currentDeviation = getPriceDeviation();
        if (currentDeviation >= MAX_DEVIATION) {
            return true;
        }
        return false;
    }

    /// @notice Return the absolute fractional deviation from the target price (18 decimals).
    function getPriceDeviation() public view returns (uint256) {
        uint256 marketPrice = getTWAP();
        uint256 deviation = marketPrice > targetPrice
            ? marketPrice - targetPrice
            : targetPrice - marketPrice;
        return (deviation * 1e18) / targetPrice;
    }

    /// @notice Internal P-controller logic. Adjusts `currentInterestRate`.
    function _updateController() internal {
        uint256 marketPrice = getTWAP();

        int256 error = int256(marketPrice) - int256(targetPrice);

        // P-controller: newRate = baseRate - (Kp * error / 1e18)
        // price > target ⇒ raise rate (discourage minting)
        // price < target ⇒ lower rate (encourage minting)
        int256 adjustment = (error * int256(KP)) / int256(1e18);
        int256 newRate = int256(BASE_RATE) - adjustment;

        if (newRate < int256(MIN_RATE)) newRate = int256(MIN_RATE);
        if (newRate > int256(MAX_RATE)) newRate = int256(MAX_RATE);

        currentInterestRate = uint256(newRate);
        lastControllerUpdate = block.timestamp;

        emit ControllerUpdate(currentInterestRate, marketPrice, targetPrice, error);
    }

    // ──────────────────────────────────────────────
    //  TWAP Oracle
    // ──────────────────────────────────────────────

    /// @notice Get the TWAP price from the Uniswap V4 oracle. Falls back to targetPrice.
    function getTWAP() public view returns (uint256) {
        try twapOracle.getTwap(poolId, TWAP_WINDOW) returns (uint160 sqrtTwapPriceX96) {
            return _sqrtPriceToPrice(sqrtTwapPriceX96);
        } catch {
            return targetPrice; // Safe fallback
        }
    }

    /// @notice Convert a sqrtPriceX96 value to a regular price with 18 decimals.
    /// @dev Splits the bit-shift to avoid intermediate overflow for large prices.
    function _sqrtPriceToPrice(uint160 sqrtPriceX96) internal pure returns (uint256) {
        uint256 sqrtPrice = uint256(sqrtPriceX96);
        uint256 priceX192 = sqrtPrice * sqrtPrice;
        // Split 2^192 shift into two 2^96 shifts to prevent overflow on * 1e18
        uint256 priceX96 = priceX192 >> 96;
        return (priceX96 * 1e18) >> 96;
    }

    // ──────────────────────────────────────────────
    //  View helpers
    // ──────────────────────────────────────────────

    /// @notice Current interest rate set by the P-controller.
    function getCurrentRate() external view returns (uint256) {
        return currentInterestRate;
    }

    /// @notice Current market price from the TWAP oracle.
    function getMarketPrice() external view returns (uint256) {
        return getTWAP();
    }

    /// @notice Aggregate protocol statistics for front-ends and agents.
    function getProtocolStats()
        external
        view
        returns (
            uint256 _totalSupply,
            uint256 usdcReserves,
            uint256 currentRate,
            uint256 marketPrice,
            uint256 deviation,
            uint256 feesCollected
        )
    {
        _totalSupply = totalSupply();
        uint256 usdcBalance = usdc.balanceOf(address(this));
        usdcReserves = usdcBalance > collectedFees ? usdcBalance - collectedFees : 0;
        currentRate = currentInterestRate;
        marketPrice = getTWAP();
        deviation = getPriceDeviation();
        feesCollected = collectedFees;
    }

    // ──────────────────────────────────────────────
    //  Admin
    // ──────────────────────────────────────────────

    /// @notice Withdraw accumulated protocol fees to `feeRecipient`.
    function withdrawFees() external onlyOwner {
        uint256 fees = collectedFees;
        require(fees > 0, "No fees to withdraw");
        collectedFees = 0;
        usdc.safeTransfer(feeRecipient, fees);
        emit FeesWithdrawn(feeRecipient, fees);
    }

    /// @notice Force a controller update regardless of timing/deviation checks.
    function forceControllerUpdate() external onlyOwner {
        _updateController();
    }

    /// @notice Update the fee recipient address.
    function setFeeRecipient(address _newRecipient) external onlyOwner {
        require(_newRecipient != address(0), "Invalid address");
        address old = feeRecipient;
        feeRecipient = _newRecipient;
        emit FeeRecipientUpdated(old, _newRecipient);
    }

    /// @notice Pause deposits and withdrawals in an emergency.
    function pause() external onlyOwner {
        _pause();
    }

    /// @notice Unpause deposits and withdrawals.
    function unpause() external onlyOwner {
        _unpause();
    }
}
