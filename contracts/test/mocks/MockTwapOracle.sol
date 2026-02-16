// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "../../src/interfaces/ITwapOracle.sol";

/// @notice Controllable mock TWAP oracle for testing the P-controller logic.
contract MockTwapOracle is ITwapOracle {
    uint160 public sqrtTwapPriceX96;
    bool public shouldRevert;

    /// @notice Set the mock to return a sqrt price corresponding to the given
    ///         18-decimal price. price = (sqrtPriceX96)^2 / 2^192 * 1e18
    ///         => sqrtPriceX96 = sqrt(price * 2^192 / 1e18)
    function setPrice(uint256 price18) external {
        // price18 is e.g. 1e18 for $1.00
        // sqrtPriceX96 = sqrt(price18 * 2^192 / 1e18)
        //              = sqrt(price18) * 2^96 / sqrt(1e18)
        // sqrt(1e18) = 1e9
        uint256 sqrtPrice = _sqrt(price18) * (1 << 96) / 1e9;
        sqrtTwapPriceX96 = uint160(sqrtPrice);
    }

    /// @notice Directly set the sqrtPriceX96 value.
    function setSqrtPrice(uint160 _sqrtPrice) external {
        sqrtTwapPriceX96 = _sqrtPrice;
    }

    /// @notice Toggle revert behavior to test fallback paths.
    function setShouldRevert(bool _shouldRevert) external {
        shouldRevert = _shouldRevert;
    }

    function getTwap(bytes32, uint32) external view override returns (uint160) {
        require(!shouldRevert, "MockTwapOracle: forced revert");
        return sqrtTwapPriceX96;
    }

    /// @dev Babylonian integer square root.
    function _sqrt(uint256 x) internal pure returns (uint256 y) {
        if (x == 0) return 0;
        uint256 z = (x + 1) / 2;
        y = x;
        while (z < y) {
            y = z;
            z = (x / z + z) / 2;
        }
    }
}
