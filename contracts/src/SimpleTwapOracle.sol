// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "./interfaces/ITwapOracle.sol";
import "./interfaces/IUniswapV4.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/// @title SimpleTwapOracle
/// @notice Reads the current spot sqrtPriceX96 from the Uniswap V4 PoolManager
///         and normalizes it for the USDC(6-decimal)/PID(18-decimal) pair so that
///         PIDStablecoin._sqrtPriceToPrice() returns ~1e18 at a $1 peg.
/// @dev    The normalization divides the raw sqrtPriceX96 by 1e6 to account for
///         the 12-decimal gap between USDC and PID.
///         Falls back to an admin-set manual price when the pool has no liquidity.
contract SimpleTwapOracle is ITwapOracle, Ownable {
    IPoolManager public immutable poolManager;

    /// @notice The pool ID this oracle serves (set after deployment).
    bytes32 public poolId;

    /// @notice True when token0 (lower address) is USDC.
    bool public isToken0USDC;

    /// @notice Admin-set fallback sqrtPriceX96 used before the pool has liquidity.
    uint160 public manualSqrtPriceX96;

    event PoolIdSet(bytes32 indexed poolId, bool isToken0USDC);
    event ManualPriceSet(uint160 sqrtPriceX96);

    constructor(address _poolManager, address _owner) Ownable(_owner) {
        require(_poolManager != address(0), "Invalid PoolManager");
        poolManager = IPoolManager(_poolManager);
    }

    /// @notice Called once after the pool is created to wire up the oracle.
    function setPoolId(bytes32 _poolId, bool _isToken0USDC) external onlyOwner {
        poolId = _poolId;
        isToken0USDC = _isToken0USDC;
        emit PoolIdSet(_poolId, _isToken0USDC);
    }

    /// @notice Set a manual fallback price for bootstrapping.
    function setManualSqrtPriceX96(uint160 _sqrtPriceX96) external onlyOwner {
        manualSqrtPriceX96 = _sqrtPriceX96;
        emit ManualPriceSet(_sqrtPriceX96);
    }

    /// @dev Storage slot index of the `pools` mapping in the V4 PoolManager.
    bytes32 internal constant POOLS_SLOT = bytes32(uint256(6));

    /// @inheritdoc ITwapOracle
    /// @dev Reads sqrtPriceX96 from the PoolManager via `extsload` (V4 uses
    ///      extsload instead of view getters). Then normalizes the value so
    ///      that PIDStablecoin._sqrtPriceToPrice(result) yields ~1e18 at $1.
    function getTwap(bytes32 _poolId, uint32 /* twapWindow */) external view override returns (uint160) {
        bytes32 pid = _poolId == bytes32(0) ? poolId : _poolId;
        require(pid != bytes32(0), "Pool ID not set");

        // Compute the storage slot for pools[poolId].slot0
        // Mirrors v4-core StateLibrary: keccak256(abi.encodePacked(poolId, POOLS_SLOT))
        bytes32 stateSlot = keccak256(abi.encodePacked(pid, POOLS_SLOT));

        // Read packed Slot0 from PoolManager storage
        bytes32 slot0Data = poolManager.extsload(stateSlot);

        // Extract sqrtPriceX96 from the lower 160 bits
        uint160 sqrtPriceX96 = uint160(uint256(slot0Data));

        // If pool has no liquidity yet, use admin-set fallback
        if (sqrtPriceX96 == 0) {
            require(manualSqrtPriceX96 != 0, "No price available");
            return manualSqrtPriceX96;
        }

        // Normalize for the 12-decimal gap between USDC(6) and PID(18).
        // Dividing by 1e6 (= sqrt(1e12)) so _sqrtPriceToPrice returns ~1e18 at $1.
        return uint160(uint256(sqrtPriceX96) / 1e6);
    }
}
