// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Script.sol";
import "../src/MondayTradeOracle.sol";

/// @title ConfigurePool
/// @notice Configures the Monday Trade oracle with pool details after pool creation
contract ConfigurePool is Script {
    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);
        
        // Get addresses from environment
        address oracleAddress = vm.envAddress("ORACLE_ADDRESS");
        address poolAddress = vm.envAddress("POOL_ADDRESS");
        address usdcAddress = vm.envAddress("USDC_ADDRESS");
        address pidAddress = vm.envAddress("PID_ADDRESS");
        
        // Determine token order
        bool usdcIsToken0 = uint160(usdcAddress) < uint160(pidAddress);
        
        console.log("=== ConfigurePool: Setting up Monday Trade Oracle ===");
        console.log("Deployer:", deployer);
        console.log("Oracle:", oracleAddress);
        console.log("Pool:", poolAddress);
        console.log("USDC:", usdcAddress);
        console.log("PID:", pidAddress);
        console.log("USDC is token0:", usdcIsToken0);
        
        vm.startBroadcast(deployerKey);
        
        MondayTradeOracle oracle = MondayTradeOracle(oracleAddress);
        oracle.setPool(
            poolAddress,
            usdcIsToken0 ? usdcAddress : pidAddress, // token0
            usdcIsToken0 ? pidAddress : usdcAddress, // token1
            usdcIsToken0,                            // isToken0Stable
            6,                                       // USDC decimals
            18                                       // PID decimals
        );
        
        console.log("Pool configured successfully!");
        console.log("Oracle now tracks Monday Trade pool for price feeds");
        
        vm.stopBroadcast();
    }
}
