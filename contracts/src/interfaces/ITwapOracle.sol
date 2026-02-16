// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

/// @title ITwapOracle
/// @notice Interface for querying TWAP prices from a Uniswap V4 TWAP hook/oracle
interface ITwapOracle {
    /// @notice Returns the time-weighted average sqrtPriceX96 over the given window
    /// @param poolId The Uniswap V4 pool identifier
    /// @param twapWindow The lookback window in seconds
    /// @return sqrtTwapPriceX96 The TWAP sqrt price in Q64.96 format
    function getTwap(bytes32 poolId, uint32 twapWindow) external view returns (uint160 sqrtTwapPriceX96);
}
