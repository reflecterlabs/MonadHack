// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/// @notice Minimal mock USDC for testing. Uses 6 decimals like real USDC, but
///         for simplicity in this protocol the amounts are treated as 18-decimal
///         units by the stablecoin contract. Adjust as needed.
contract MockUSDC is ERC20 {
    constructor() ERC20("USD Coin", "USDC") {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    function burn(address from, uint256 amount) external {
        _burn(from, amount);
    }
}
