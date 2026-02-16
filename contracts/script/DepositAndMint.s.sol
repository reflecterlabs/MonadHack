// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Script.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "../src/PIDStablecoin.sol";

/// @title DepositAndMint
/// @notice Deposits USDC and mints PID tokens
contract DepositAndMint is Script {
    address constant USDC = 0x534b2f3A21130d7a60830c2Df862319e593943A3;
    
    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);
        address pidAddress = vm.envAddress("PID_ADDRESS");
        uint256 depositAmount = vm.envUint("DEPOSIT_AMOUNT"); // Amount in USDC (6 decimals)
        
        console.log("=== DepositAndMint: Minting PID tokens ===");
        console.log("PID Contract:", pidAddress);
        console.log("Deposit Amount:", depositAmount, "USDC");
        
        PIDStablecoin pid = PIDStablecoin(pidAddress);
        IERC20 usdc = IERC20(USDC);
        
        uint256 usdcBalance = usdc.balanceOf(deployer);
        console.log("USDC Balance:", usdcBalance);
        
        require(usdcBalance >= depositAmount, "Insufficient USDC balance");
        
        vm.startBroadcast(deployerKey);
        
        // Approve USDC
        usdc.approve(pidAddress, depositAmount);
        console.log("USDC approved");
        
        // Deposit and mint PID
        pid.deposit(depositAmount);
        
        uint256 pidBalance = pid.balanceOf(deployer);
        console.log("PID Balance after deposit:", pidBalance);
        
        vm.stopBroadcast();
        
        console.log("\n=== Summary ===");
        console.log("Deposited:", depositAmount, "USDC");
        console.log("Received:", pidBalance, "PID");
        console.log("Fee (0.1%):", depositAmount / 1000, "USDC");
    }
}
