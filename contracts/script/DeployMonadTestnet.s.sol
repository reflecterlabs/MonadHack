// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Script.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "../src/PIDStablecoin.sol";
import "../src/MondayTradeOracle.sol";
import "../src/mocks/MockUSDCMonad.sol";

/// @title DeployMonadTestnet
/// @notice Deploys MockUSDC + PIDStablecoin to Monad Testnet with Monday Trade Oracle
/// @dev Deploys MockUSDC, mints tokens to deployer, then deploys oracle and PID
contract DeployMonadTestnet is Script {
    // ── Amounts ─────────────────────────────────────────
    uint256 constant MINT_AMOUNT = 10000 * 1e6; // 10,000 mUSDC
    uint256 constant INITIAL_DEPOSIT = 1000 * 1e6; // 1,000 mUSDC for initial PID mint
    
    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);
        
        console.log("=== DeployMonadTestnet: Deploy to Monad Testnet ===");
        console.log("Deployer:", deployer);
        console.log("Deployer MON balance:", deployer.balance);
        
        vm.startBroadcast(deployerKey);
        
        // 1. Deploy MockUSDC
        MockUSDCMonad usdc = new MockUSDCMonad(deployer);
        console.log("MockUSDC deployed at:", address(usdc));
        
        // 2. Mint USDC to deployer
        usdc.mint(deployer, MINT_AMOUNT);
        console.log("Minted", MINT_AMOUNT / 1e6, "mUSDC to deployer");
        
        // 3. Deploy Monday Trade Oracle
        MondayTradeOracle oracle = new MondayTradeOracle(deployer);
        console.log("MondayTradeOracle deployed at:", address(oracle));
        
        // 4. Predict PID address
        address predictedPID = vm.computeCreateAddress(deployer, vm.getNonce(deployer));
        console.log("Predicted PIDStablecoin address:", predictedPID);
        
        // 5. Deploy PIDStablecoin
        PIDStablecoin pid = new PIDStablecoin(
            address(usdc),
            address(oracle),
            bytes32(0), // No poolId for Monday Trade initially
            deployer,   // feeRecipient
            deployer,   // owner
            6           // USDC decimals
        );
        
        require(address(pid) == predictedPID, "Address prediction mismatch!");
        console.log("PIDStablecoin deployed at:", address(pid));
        
        // 6. Approve and deposit initial USDC to mint PID
        usdc.approve(address(pid), INITIAL_DEPOSIT);
        pid.deposit(INITIAL_DEPOSIT);
        
        uint256 pidBalance = pid.balanceOf(deployer);
        console.log("PID minted successfully");
        
        // 7. Calculate remaining USDC for liquidity
        uint256 remainingUsdc = MINT_AMOUNT - INITIAL_DEPOSIT;
        
        vm.stopBroadcast();
        
        // Summary
        console.log("\n=== DEPLOYMENT SUCCESSFUL ===");
        console.log("Network: Monad Testnet (Chain ID: 10143)");
        console.log("MockUSDC: ", address(usdc));
        console.log("MondayTradeOracle: ", address(oracle));
        console.log("PIDStablecoin: ", address(pid));
        console.log("\n=== BALANCES ===");
        console.log("Deployer mUSDC:", usdc.balanceOf(deployer) / 1e6);
        console.log("Deployer PID:", pid.balanceOf(deployer) / 1e18);
        console.log("\n=== NEXT STEPS ===");
        console.log("1. Create PID/mUSDC pool on Monday Trade");
        console.log("2. Add liquidity with remaining mUSDC and PID");
        console.log("3. Note the pool address from Monday Trade");
        console.log("4. Run ConfigurePool.s.sol to configure the oracle");
        console.log("\nTo configure pool later:");
        console.log("export ORACLE_ADDRESS=", address(oracle));
        console.log("export POOL_ADDRESS=<monday_trade_pool_address>");
        console.log("export PID_ADDRESS=", address(pid));
        console.log("export USDC_ADDRESS=", address(usdc));
        console.log("forge script script/ConfigurePool.s.sol --rpc-url $MONAD_TESTNET_RPC_URL --broadcast -vvvv");
    }
}
