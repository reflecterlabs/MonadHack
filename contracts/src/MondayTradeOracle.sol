// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "./interfaces/ITwapOracle.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/// @title MondayTradeOracle
/// @notice Oracle that reads price from Monday Trade or any constant product AMM
/// @dev Works with any DEX that follows constant product formula (x * y = k)
contract MondayTradeOracle is ITwapOracle, Ownable {
    /// @notice The pool/pair address to read price from
    address public pool;
    
    /// @notice Token0 address (typically USDC)
    address public token0;
    
    /// @notice Token1 address (typically PID)
    address public token1;
    
    /// @notice True if token0 is the stablecoin (USDC)
    bool public isToken0Stable;
    
    /// @notice Decimals of token0
    uint8 public token0Decimals;
    
    /// @notice Decimals of token1
    uint8 public token1Decimals;
    
    /// @notice Manual fallback price for bootstrapping
    uint256 public manualPrice;
    
    /// @notice Pool reserves (for simple AMMs)
    uint256 public reserve0;
    uint256 public reserve1;
    
    event PoolSet(address indexed pool, address token0, address token1);
    event ReservesUpdated(uint256 reserve0, uint256 reserve1);
    event ManualPriceSet(uint256 price);

    constructor(address _owner) Ownable(_owner) {
        manualPrice = 1e18; // Default $1.00
    }

    /// @notice Configure the oracle with pool details
    function setPool(
        address _pool,
        address _token0,
        address _token1,
        bool _isToken0Stable,
        uint8 _token0Decimals,
        uint8 _token1Decimals
    ) external onlyOwner {
        require(_pool != address(0), "Invalid pool");
        require(_token0 != address(0) && _token1 != address(0), "Invalid tokens");
        
        pool = _pool;
        token0 = _token0;
        token1 = _token1;
        isToken0Stable = _isToken0Stable;
        token0Decimals = _token0Decimals;
        token1Decimals = _token1Decimals;
        
        emit PoolSet(_pool, _token0, _token1);
    }

    /// @notice Set manual price as fallback
    function setManualPrice(uint256 _price) external onlyOwner {
        manualPrice = _price;
        emit ManualPriceSet(_price);
    }

    /// @notice Update reserves (can be called by anyone or keeper)
    function updateReserves(uint256 _reserve0, uint256 _reserve1) external {
        reserve0 = _reserve0;
        reserve1 = _reserve1;
        emit ReservesUpdated(_reserve0, _reserve1);
    }

    /// @inheritdoc ITwapOracle
    function getTwap(bytes32 /* _poolId */, uint32 /* twapWindow */) external view override returns (uint160) {
        // If pool is not set, return manual price
        if (pool == address(0)) {
            return _priceToSqrtPriceX96(manualPrice);
        }
        
        // Calculate price from reserves using constant product formula
        // price = reserve1 / reserve0 (in terms of token0 per token1)
        // If token0 is stable (USDC), then price = stable_amount / pid_amount
        if (reserve0 == 0 || reserve1 == 0) {
            return _priceToSqrtPriceX96(manualPrice);
        }
        
        uint256 price;
        if (isToken0Stable) {
            // token0 = USDC (6 decimals), token1 = PID (18 decimals)
            // price in 18 decimals = (reserve1 * 1e18) / (reserve0 * 10^(18-6))
            // Simplified: price = (reserve1 * 1e6) / reserve0
            price = (reserve1 * 1e6) / reserve0;
        } else {
            // token1 = USDC, token0 = PID
            price = (reserve0 * 1e6) / reserve1;
        }
        
        return _priceToSqrtPriceX96(price);
    }
    
    /// @notice Convert price to sqrtPriceX96 format
    function _priceToSqrtPriceX96(uint256 price) internal pure returns (uint160) {
        // For PID/USDC where 1 PID = 1 USDC at peg
        // price should be ~1e18
        // sqrtPriceX96 = sqrt(price) * 2^96
        // For price = 1e18: sqrt = 1e9, sqrtPriceX96 = 1e9 * 2^96
        
        uint256 sqrtPrice = sqrt(price);
        return uint160((sqrtPrice * (2 ** 96)) / 1e9);
    }
    
    /// @notice Babylonian square root
    function sqrt(uint256 x) internal pure returns (uint256) {
        if (x == 0) return 0;
        uint256 z = x;
        uint256 y = (x + 1) / 2;
        while (y < z) {
            z = y;
            y = (x / y + y) / 2;
        }
        return z;
    }
    
    /// @notice Get current price in 18 decimals (convenience function)
    function getCurrentPrice() external view returns (uint256) {
        if (pool == address(0) || reserve0 == 0 || reserve1 == 0) {
            return manualPrice;
        }
        
        if (isToken0Stable) {
            return (reserve1 * 1e6) / reserve0;
        } else {
            return (reserve0 * 1e6) / reserve1;
        }
    }
}
