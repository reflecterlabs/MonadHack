// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/// @title MockUSDCMonad
/// @notice Mock USDC token for Monad testnet with minting capabilities
contract MockUSDCMonad is ERC20, Ownable {
    uint8 private constant _DECIMALS = 6;
    
    event Mint(address indexed to, uint256 amount);
    event Burn(address indexed from, uint256 amount);
    
    constructor(address _owner) ERC20("Mock USDC", "mUSDC") Ownable(_owner) {}
    
    function decimals() public pure override returns (uint8) {
        return _DECIMALS;
    }
    
    /// @notice Mint tokens to an address
    function mint(address to, uint256 amount) external onlyOwner {
        _mint(to, amount);
        emit Mint(to, amount);
    }
    
    /// @notice Burn tokens from an address
    function burn(address from, uint256 amount) external onlyOwner {
        _burn(from, amount);
        emit Burn(from, amount);
    }
    
    /// @notice Convenience function to mint to self
    function mintToSelf(uint256 amount) external onlyOwner {
        _mint(msg.sender, amount);
        emit Mint(msg.sender, amount);
    }
}
