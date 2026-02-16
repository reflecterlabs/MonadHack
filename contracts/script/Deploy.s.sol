// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Script.sol";
import "../src/PIDStablecoin.sol";

/// @notice Deployment script for PIDStablecoin on Base Sepolia.
contract DeployScript is Script {
    // Base Sepolia USDC address
    address constant USDC = 0x036CbD53842c5426634e7929541eC2318f3dCF7e;

    function run() external {
        // Read deployment config from environment
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);
        address twapOracle = vm.envAddress("TWAP_ORACLE_ADDRESS");
        bytes32 poolId = vm.envBytes32("POOL_ID");
        address feeRecipient = vm.envOr("FEE_RECIPIENT", deployer);

        console.log("Deployer:", deployer);
        console.log("TWAP Oracle:", twapOracle);
        console.log("Fee Recipient:", feeRecipient);

        vm.startBroadcast(deployerKey);

        PIDStablecoin pid = new PIDStablecoin(
            USDC,
            twapOracle,
            poolId,
            feeRecipient,
            deployer,
            6 // USDC decimals on Base Sepolia
        );

        console.log("PIDStablecoin deployed at:", address(pid));

        vm.stopBroadcast();
    }
}
