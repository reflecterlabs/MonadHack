// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Script.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "../src/PIDStablecoin.sol";
import "../src/SimpleTwapOracle.sol";
import "../src/interfaces/IUniswapV4.sol";

/// @title CreatePool
/// @notice All-in-one deployment: Oracle + PIDStablecoin + Uniswap V4 pool + initial liquidity.
contract CreatePool is Script {
    // ── Base Sepolia addresses ──────────────────────────
    address constant USDC = 0x036CbD53842c5426634e7929541eC2318f3dCF7e;
    address constant POOL_MANAGER = 0x05E73354cFDd6745C338b50BcFDfA3Aa6fA03408;
    address constant POOL_MODIFY_LIQ = 0x37429cD17Cb1454C34E7F50b09725202Fd533039;

    // ── Uniswap V4 pool parameters ─────────────────────
    uint24 constant POOL_FEE = 500;
    int24 constant TICK_SPACING = 10;
    int24 constant MIN_TICK = -887270;
    int24 constant MAX_TICK = 887270;

    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);

        console.log("=== CreatePool: All-in-one Deploy ===");
        console.log("Deployer:", deployer);

        vm.startBroadcast(deployerKey);

        // 1. Deploy Oracle
        SimpleTwapOracle oracle = new SimpleTwapOracle(POOL_MANAGER, deployer);
        console.log("Oracle:", address(oracle));

        // 2. Predict PID address
        address predictedPID = vm.computeCreateAddress(deployer, vm.getNonce(deployer));
        console.log("Predicted PID:", predictedPID);

        // 3. Build PoolKey
        bool usdcIsToken0 = uint160(USDC) < uint160(predictedPID);
        PoolKey memory poolKey = _buildPoolKey(usdcIsToken0, predictedPID);
        bytes32 computedPoolId = keccak256(abi.encode(poolKey));
        console.log("USDC is token0:", usdcIsToken0);

        // 4. Deploy PIDStablecoin
        PIDStablecoin pid = new PIDStablecoin(USDC, address(oracle), computedPoolId, deployer, deployer, 6);
        require(address(pid) == predictedPID, "Address prediction mismatch!");
        console.log("PIDStablecoin:", address(pid));

        // 5. Configure oracle
        oracle.setPoolId(computedPoolId, usdcIsToken0);

        // 6. Initialize pool
        uint160 sqrtPriceX96 = _computeSqrtPrice(usdcIsToken0);
        IPoolManager(POOL_MANAGER).initialize(poolKey, sqrtPriceX96);
        oracle.setManualSqrtPriceX96(sqrtPriceX96);
        console.log("Pool initialized, sqrtPriceX96:", uint256(sqrtPriceX96));

        // 7. Deposit USDC & add liquidity
        _depositAndAddLiquidity(deployer, pid, poolKey);

        vm.stopBroadcast();

        // Summary
        console.log("=== Summary ===");
        console.log("Oracle:        ", address(oracle));
        console.log("PIDStablecoin: ", address(pid));
        console.logBytes32(computedPoolId);
    }

    function _buildPoolKey(bool usdcIsToken0, address pidAddr) internal pure returns (PoolKey memory) {
        if (usdcIsToken0) {
            return PoolKey({
                currency0: Currency.wrap(USDC),
                currency1: Currency.wrap(pidAddr),
                fee: POOL_FEE,
                tickSpacing: TICK_SPACING,
                hooks: IHooks(address(0))
            });
        } else {
            return PoolKey({
                currency0: Currency.wrap(pidAddr),
                currency1: Currency.wrap(USDC),
                fee: POOL_FEE,
                tickSpacing: TICK_SPACING,
                hooks: IHooks(address(0))
            });
        }
    }

    function _computeSqrtPrice(bool usdcIsToken0) internal pure returns (uint160) {
        if (usdcIsToken0) {
            // price = PID/USDC = 1e18/1e6 = 1e12 → sqrt = 1e6 → sqrtPriceX96 = 1e6 * 2^96
            return uint160(1e6 * (2 ** 96));
        } else {
            // price = USDC/PID = 1e6/1e18 = 1e-12 → sqrtPriceX96 = 2^96 / 1e6
            return uint160(uint256(2 ** 96) / 1e6);
        }
    }

    function _depositAndAddLiquidity(address deployer, PIDStablecoin pid, PoolKey memory poolKey) internal {
        uint256 usdcBal = IERC20(USDC).balanceOf(deployer);
        console.log("Deployer USDC balance:", usdcBal);

        if (usdcBal == 0) {
            console.log("No USDC - skipping deposit & liquidity");
            return;
        }

        // Deposit half of USDC to mint PID
        uint256 depositAmt = usdcBal / 2;
        IERC20(USDC).approve(address(pid), depositAmt);
        pid.deposit(depositAmt);
        console.log("PID minted:", pid.balanceOf(deployer));

        // Add liquidity with remaining balances
        uint256 usdcForLiq = IERC20(USDC).balanceOf(deployer);
        uint256 pidForLiq = pid.balanceOf(deployer);

        if (usdcForLiq == 0 || pidForLiq == 0) {
            console.log("Insufficient balances for liquidity");
            return;
        }

        IERC20(USDC).approve(POOL_MODIFY_LIQ, usdcForLiq);
        pid.approve(POOL_MODIFY_LIQ, pidForLiq);

        int24 tickLower = (MIN_TICK / TICK_SPACING) * TICK_SPACING;
        int24 tickUpper = (MAX_TICK / TICK_SPACING) * TICK_SPACING;
        int256 liqDelta = int256(usdcForLiq < pidForLiq ? usdcForLiq : pidForLiq);

        IPoolModifyLiquidityTest(POOL_MODIFY_LIQ).modifyLiquidity(
            poolKey,
            ModifyLiquidityParams({
                tickLower: tickLower,
                tickUpper: tickUpper,
                liquidityDelta: liqDelta,
                salt: bytes32(0)
            }),
            ""
        );
        console.log("Liquidity added!");
    }
}
