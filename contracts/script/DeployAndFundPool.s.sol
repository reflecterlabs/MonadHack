// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Script.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "../src/SimplePool.sol";
import "../src/MondayTradeOracle.sol";

/// @title DeployAndFundPool
/// @notice Deploys SimplePool, adds liquidity, and configures the oracle
contract DeployAndFundPool is Script {
    // Amounts for liquidity (using 50% of remaining balance)
    uint256 constant USDC_LIQUIDITY = 4500 * 1e6;  // 4,500 mUSDC
    uint256 constant PID_LIQUIDITY = 450 * 1e18;   // 450 PID (keeping some for testing)
    
    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);
        
        // Get addresses from environment
        address usdcAddress = vm.envAddress("USDC_ADDRESS");
        address pidAddress = vm.envAddress("PID_ADDRESS");
        address oracleAddress = vm.envAddress("ORACLE_ADDRESS");
        
        console.log("=== DeployAndFundPool: Creating Pool and Adding Liquidity ===");
        console.log("Deployer:", deployer);
        console.log("USDC:", usdcAddress);
        console.log("PID:", pidAddress);
        console.log("Oracle:", oracleAddress);
        
        // Check balances before
        IERC20 usdc = IERC20(usdcAddress);
        IERC20 pid = IERC20(pidAddress);
        
        console.log("Deployer USDC balance:", usdc.balanceOf(deployer) / 1e6);
        console.log("Deployer PID balance:", pid.balanceOf(deployer) / 1e18);
        
        // Determine token order (address sorting)
        address token0 = usdcAddress < pidAddress ? usdcAddress : pidAddress;
        address token1 = usdcAddress < pidAddress ? pidAddress : usdcAddress;
        bool usdcIsToken0 = usdcAddress < pidAddress;
        
        console.log("Token0:", token0);
        console.log("Token1:", token1);
        console.log("USDC is token0:", usdcIsToken0);
        
        vm.startBroadcast(deployerKey);
        
        // 1. Deploy SimplePool
        SimplePool pool = new SimplePool(token0, token1, deployer);
        console.log("SimplePool deployed at:", address(pool));
        
        // 2. Transfer tokens to pool
        if (usdcIsToken0) {
            usdc.transfer(address(pool), USDC_LIQUIDITY);
            pid.transfer(address(pool), PID_LIQUIDITY);
        } else {
            pid.transfer(address(pool), PID_LIQUIDITY);
            usdc.transfer(address(pool), USDC_LIQUIDITY);
        }
        console.log("Transferred tokens to pool");
        
        // 3. Mint LP tokens
        pool.mint(deployer);
        console.log("Minted LP tokens");
        
        // 4. Get reserves
        (uint256 reserve0, uint256 reserve1) = pool.getReserves();
        console.log("Pool reserve0:", reserve0);
        console.log("Pool reserve1:", reserve1);
        
        // 5. Configure oracle
        MondayTradeOracle oracle = MondayTradeOracle(oracleAddress);
        oracle.setPool(
            address(pool),
            token0,
            token1,
            usdcIsToken0,
            6,  // USDC decimals
            18  // PID decimals
        );
        
        // 6. Update oracle reserves
        oracle.updateReserves(reserve0, reserve1);
        console.log("Oracle configured with pool");
        
        vm.stopBroadcast();
        
        // Check balances after
        console.log("\n=== FINAL BALANCES ===");
        console.log("Deployer USDC:", usdc.balanceOf(deployer) / 1e6);
        console.log("Deployer PID:", pid.balanceOf(deployer) / 1e18);
        console.log("Pool USDC:", usdc.balanceOf(address(pool)) / 1e6);
        console.log("Pool PID:", pid.balanceOf(address(pool)) / 1e18);
        console.log("LP tokens:", pool.balanceOf(deployer));
        
        console.log("\n=== DEPLOYMENT COMPLETE ===");
        console.log("Pool Address:", address(pool));
        console.log("Pool is ready for trading!");
        
        // Output for .env update
        console.log("\n=== UPDATE YOUR .ENV ===");
        console.log("POOL_ADDRESS=", address(pool));
        console.log("SIMPLE_POOL=", address(pool));
    }
}
