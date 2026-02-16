# PID Stablecoin Protocol

## Overview

A PID-controlled stablecoin deployed on **Base Sepolia** with automatic interest rate adjustments, 1:1 USDC backing, a Uniswap V4 TWAP oracle, and 0.1% protocol fees.

**Status: Deployed and live on Base Sepolia. Pool created with initial liquidity.**

---

## Deployed Contracts (Base Sepolia — Chain ID 84532)

| Contract | Address | Created by us? |
|----------|---------|---------------|
| **PIDStablecoin** | `0x9877748af721b443ba6b2f6ca8eaebe373bf4ebf` | Yes |
| **SimpleTwapOracle** | `0xe12c657b5f6a6bc7ff862764fffb73c9c46397dd` | Yes |
| **USDC** | `0x036CbD53842c5426634e7929541eC2318f3dCF7e` | No — Circle's official Base Sepolia USDC (6 decimals) |
| **Uniswap V4 PoolManager** | `0x05E73354cFDd6745C338b50BcFDfA3Aa6fA03408` | No — pre-existing Uniswap V4 deployment |
| **PoolModifyLiquidityTest** | `0x37429cD17Cb1454C34E7F50b09725202Fd533039` | No — Uniswap V4 helper for adding liquidity |

**Pool ID:** `0x533355f9260c93bdfa680bf7731175f8219c346c7c7d9f058b346f495e7249ae`

**Deployer / Owner / Fee Recipient:** `0xc4eAb635B40bF49907375c3C7bd2495e3fDe79df`

**Explorer:** https://sepolia.basescan.org

### Key Deployment Transactions

| Action | Transaction Hash |
|--------|-----------------|
| Deploy Oracle | `0x17883c4e1acd639b87a94dbc309fa3c7d21d3de0ef0dbb95f2974a386caa9a82` |
| Deploy PIDStablecoin | `0xedf44a29741bb89c68d6f57c5ef90c9180e3dcceeb043be8bbcb5b822331e386` |
| Initialize Pool | `0x8871514fca67641f248a237e3ed00c2727e8c2195c9242a2fbf3023d3ca60468` |
| Add Liquidity | `0xdd4e640d68757a9b64220d52606c38db75d430450116058a7a1d52d644f0d238` |

---

## Protocol Parameters

```
Target Price:        $1.00 (1e18 in 18-decimal representation)
Protocol Fee:        0.1% (10 basis points) on deposit and withdraw
Base Interest Rate:  5% annually (5e16)
Proportional Gain:   Kp = 0.001 (1e15)
TWAP Window:         1 hour (3600 seconds)
Update Interval:     4 hours minimum between auto-updates
Max Deviation:       2% triggers immediate controller update
Rate Bounds:         0% — 20%
Decimal Offset:      1e12 (scales USDC 6-dec amounts to PID 18-dec amounts)
```

---

## Current On-Chain State

*Last updated: 2026-02-11*

### Token Balances (Live)

| Location | USDC (6 dec) | PID (18 dec) |
|----------|-------------|-------------|
| PIDStablecoin contract (reserves) | **3.746247 USDC** (`3746247`) | — |
| PID Total Supply | — | **3.746247 PID** (`3746247000000000000`) |
| Uniswap V4 PoolManager (our pool) | **~8 USDC** (`8`) | **0.00000375 PID** (`3750000000000`) |
| **Collected protocol fees** | 0.003749 USDC (`3749`) | — |

### Protocol Stats (from `getProtocolStats()`)

| Metric | Value |
|--------|-------|
| Total Supply | 3.746247 PID |
| USDC Reserves | 3.746247 USDC |
| Current Interest Rate | 5.00% |
| Market Price (TWAP) | $1.00 |
| Price Deviation | 0% |
| Fees Collected | 0.003749 USDC |

### Pool State

- **sqrtPriceX96:** `79228162514264337593543950336000000` (= 1e6 * 2^96, representing $1.00 peg)
- **Tick:** 276324
- **LP Fee:** 500 (0.05%)
- **Token ordering:** USDC is token0 (lower address), PID is token1
- **Liquidity range:** Full range (tick -887270 to 887270)
- **TWAP price:** 1e18 ($1.00)
- **Interest rate:** 5e16 (5% — base rate, no deviation)

---

## How the Pool Was Created

The deployment uses a single Foundry script (`contracts/script/CreatePool.s.sol`) that executes everything in one broadcast. The main challenge was a **chicken-and-egg problem**: PIDStablecoin needs the `poolId` at construction time (it's immutable), but computing the `poolId` requires the PID token address, which doesn't exist until we deploy it.

### Solution: CREATE Address Prediction

1. **Deploy SimpleTwapOracle** — pointing to the existing Uniswap V4 PoolManager.
2. **Predict PID address** — using `vm.computeCreateAddress(deployer, nonce)` to calculate what address the next `CREATE` opcode will produce.
3. **Sort tokens** — Uniswap V4 requires `currency0 < currency1` (by address). USDC (`0x036C...`) < predicted PID (`0x9877...`), so USDC is token0.
4. **Build PoolKey** — `{currency0: USDC, currency1: PID, fee: 500, tickSpacing: 10, hooks: address(0)}`.
5. **Compute poolId** — `keccak256(abi.encode(poolKey))`.
6. **Deploy PIDStablecoin** — with the pre-computed `poolId`. Assert the deployed address matches the prediction.
7. **Configure oracle** — set the poolId and token ordering on the oracle.
8. **Initialize pool** — call `PoolManager.initialize(poolKey, sqrtPriceX96)` with a price encoding $1.00 peg.
9. **Deposit USDC to mint PID** — deposit half the deployer's USDC into PIDStablecoin to get PID tokens.
10. **Add full-range liquidity** — approve both tokens for the PoolModifyLiquidityTest helper, then call `modifyLiquidity` with full-range ticks.

### sqrtPriceX96 Calculation for $1.00 Peg

Since USDC has 6 decimals and PID has 18 decimals, at a $1 peg: 1 USDC (1e6 raw) = 1 PID (1e18 raw). The Uniswap V4 price is `token1/token0` in raw amounts:

- Price = PID/USDC = 1e18/1e6 = 1e12
- sqrtPrice = sqrt(1e12) = 1e6
- sqrtPriceX96 = 1e6 * 2^96 = `79228162514264337593543950336000000`

---

## Contract Architecture

### PIDStablecoin.sol

The main protocol contract. Handles deposits, withdrawals, fee collection, and the P-controller.

```
Constructor(usdc, twapOracle, poolId, feeRecipient, initialOwner, usdcDecimals)
```

**Immutable fields:** `usdc`, `twapOracle`, `poolId`, `decimalOffset`

**Key functions:**
- `deposit(usdcAmount)` — Transfer USDC in, mint PID tokens (scaled by `decimalOffset`), collect 0.1% fee
- `withdraw(pidAmount)` — Burn PID tokens, transfer USDC out (scaled back by `decimalOffset`), collect 0.1% fee
- `getTWAP()` — Query the oracle for the current price; falls back to $1.00 on failure
- `shouldUpdate()` / `_updateController()` — P-controller that adjusts `currentInterestRate`
- `getProtocolStats()` — Aggregate view for frontends and agents

**Decimal handling:** The `decimalOffset` (= `10^(18 - usdcDecimals)`) scales between USDC's 6-decimal amounts and PID's 18-decimal amounts. For Base Sepolia USDC, `decimalOffset = 1e12`. Depositing 1 USDC (1e6 raw) mints ~1 PID (1e18 raw). In tests, MockUSDC uses 18 decimals so `decimalOffset = 1` and no scaling occurs.

### SimpleTwapOracle.sol

Reads the current spot price from the Uniswap V4 PoolManager and normalizes it for PIDStablecoin's `_sqrtPriceToPrice()` function.

**How it reads V4 state:** Uniswap V4's PoolManager doesn't expose traditional view functions like `getSlot0()`. Instead, it provides `extsload(bytes32 slot)` for reading arbitrary storage slots. The oracle computes the correct slot using the V4 StateLibrary convention:

```
stateSlot = keccak256(abi.encodePacked(poolId, POOLS_SLOT))  // POOLS_SLOT = 6
slot0Data = poolManager.extsload(stateSlot)
sqrtPriceX96 = uint160(slot0Data)  // lower 160 bits
```

**Normalization:** Divides the raw `sqrtPriceX96` by 1e6 (= sqrt of the 1e12 decimal gap) so that `_sqrtPriceToPrice()` in PIDStablecoin returns ~1e18 at the $1 peg.

**Fallback:** If the pool has no liquidity (sqrtPriceX96 == 0), falls back to an admin-set manual price. Owner can call `setManualSqrtPriceX96()` for bootstrapping.

### IUniswapV4.sol (Minimal Inline Interfaces)

Defines the minimum types and interfaces needed to interact with Uniswap V4 without installing the full `v4-core` library (avoids dependency conflicts with OpenZeppelin):

- `Currency`, `PoolId` — custom types wrapping `address` and `bytes32`
- `PoolKey` struct — identifies a pool (currency0, currency1, fee, tickSpacing, hooks)
- `ModifyLiquidityParams` struct — parameters for adding/removing liquidity
- `IPoolManager` — `initialize()` and `extsload()`
- `IPoolModifyLiquidityTest` — `modifyLiquidity()` helper

---

## File Structure

```
contracts/
├── src/
│   ├── PIDStablecoin.sol              Main protocol contract
│   ├── SimpleTwapOracle.sol           Oracle reading V4 pool via extsload
│   └── interfaces/
│       ├── ITwapOracle.sol            Oracle interface (getTwap)
│       └── IUniswapV4.sol             Minimal V4 types & interfaces
├── test/
│   ├── PIDStablecoin.t.sol            49 unit tests (all passing)
│   └── mocks/
│       ├── MockUSDC.sol               Mock ERC20 (18 decimals for testing)
│       └── MockTwapOracle.sol         Controllable mock oracle
├── script/
│   ├── Deploy.s.sol                   Standalone PIDStablecoin deploy
│   └── CreatePool.s.sol              All-in-one: oracle + PID + pool + liquidity
├── foundry.toml                       Configured for Base Sepolia
└── broadcast/                         On-chain deployment logs
```

---

## Testing

### Unit Tests (49/49 passing)

```bash
cd contracts && forge test
```

- Constructor validation & reverts
- Deposit/withdraw with 0.1% fees
- P-controller rate adjustments (price above/below target)
- Auto-update triggers (time-based and deviation-based)
- Rate bounds enforcement (0% - 20%)
- Fee collection and withdrawal
- Pause/unpause emergency controls
- Full deposit-withdraw cycles
- Multi-user scenarios
- Fuzz tests (256 runs each)

### Redeployment

To redeploy everything from scratch:

```bash
cd contracts
# Set PRIVATE_KEY in ../.env, then:
source ../.env && export PRIVATE_KEY BASE_SEPOLIA_RPC_URL BASESCAN_API_KEY
forge script script/CreatePool.s.sol --rpc-url $BASE_SEPOLIA_RPC_URL --broadcast -vvvv
```

Note: Each redeployment creates a new PIDStablecoin at a new address (because the deployer nonce increments), which means a new poolId and a new Uniswap V4 pool. The old pool and contracts remain on-chain but are effectively abandoned.

---

## Verifying On-Chain State

```bash
RPC="https://sepolia.base.org"
PID=0x9877748af721b443ba6b2f6ca8eaebe373bf4ebf
ORACLE=0xe12c657b5f6a6bc7ff862764fffb73c9c46397dd

# Check TWAP price ($1.00 = 1e18)
cast call $PID "getTWAP()(uint256)" --rpc-url $RPC

# Check interest rate (5% = 5e16)
cast call $PID "currentInterestRate()(uint256)" --rpc-url $RPC

# Check protocol stats (totalSupply, reserves, rate, price, deviation, fees)
cast call $PID "getProtocolStats()(uint256,uint256,uint256,uint256,uint256,uint256)" --rpc-url $RPC

# Check oracle reads live pool price
POOL_ID=$(cast call $PID "poolId()(bytes32)" --rpc-url $RPC)
cast call $ORACLE "getTwap(bytes32,uint32)(uint160)" $POOL_ID 3600 --rpc-url $RPC

# Read raw pool slot0 via extsload
STATE_SLOT=$(cast keccak256 $(cast concat-hex $POOL_ID 0x0000000000000000000000000000000000000000000000000000000000000006))
cast call 0x05E73354cFDd6745C338b50BcFDfA3Aa6fA03408 "extsload(bytes32)(bytes32)" $STATE_SLOT --rpc-url $RPC
```

---

## Issues Fixed During Deployment

### 1. USDC Decimal Mismatch

**Problem:** PIDStablecoin minted PID 1:1 with raw USDC amounts. Since USDC has 6 decimals and PID has 18 decimals, depositing 7.5 USDC (7.5e6) only minted 7.5e6 PID wei (~0.000000000007 PID) instead of 7.5 PID (7.5e18).

**Fix:** Added a `decimalOffset` immutable computed from a new `_usdcDecimals` constructor parameter. `deposit()` now mints `netAmount * decimalOffset` PID. `withdraw()` divides `pidAmount / decimalOffset` to get USDC. For tests, MockUSDC uses 18 decimals so offset = 1 (no scaling), keeping all 49 tests passing unchanged.

### 2. Oracle Using Non-Existent `getSlot0()` Function

**Problem:** The PoolManager on Uniswap V4 does not have a `getSlot0(PoolId)` view function. V4 exposes state through `extsload(bytes32)` — a generic storage reader. Calling `getSlot0()` reverted, causing the TWAP to always fall back to $1.00.

**Fix:** Updated SimpleTwapOracle to compute the pool's storage slot (`keccak256(poolId ++ POOLS_SLOT)` where POOLS_SLOT = 6, matching V4's StateLibrary) and read packed slot0 data via `extsload()`. Then extracts sqrtPriceX96 from the lower 160 bits. Oracle now reads live pool prices.

### 3. `modifyLiquidity` Return Type Mismatch

**Problem:** V4's `PoolModifyLiquidityTest` returns `(BalanceDelta, BalanceDelta)` — a custom packed type. Our interface declared `returns (int256, int256)`, causing ABI decoding to fail and the transaction to revert.

**Fix:** Removed return type declarations from the interface since we don't use the return values.

### 4. Solidity Stack Too Deep

**Problem:** The `CreatePool.s.sol` script had too many local variables in a single function, exceeding the EVM's 16-slot stack limit.

**Fix:** Refactored into helper functions: `_buildPoolKey()`, `_computeSqrtPrice()`, and `_depositAndAddLiquidity()`.

---

## Remaining Work

### 1. Integration Tests Against Live Fork
Write fork tests (`forge test --fork-url $BASE_SEPOLIA_RPC_URL`) that use the real deployed contracts — verify deposit/withdraw cycles, oracle reads, and P-controller responses with actual on-chain state.

### 2. Agent Integration ✅ DONE
The TypeScript agent now reads directly from the deployed contracts:
- ✅ `CONTRACT_ADDRESS=0x9877748af721b443ba6b2f6ca8eaebe373bf4ebf` configured in `.env`
- ✅ `RPC_URL=https://sepolia.base.org` configured in `.env`
- ✅ `USE_CONTRACT_DATA=true` enabled
- ✅ All price endpoints (`/market-price`, `/twap`, `/current-rate`, `/protocol-status`) now return on-chain data with `"source": "contract"`

### 3. More Liquidity
The pool currently has minimal liquidity (~8 USDC + ~3.75e-6 PID). Adding more USDC → depositing → adding liquidity would make the oracle's price more resilient and enable meaningful swaps.

### 4. Contract Verification on BaseScan
```bash
forge verify-contract 0x9877748af721b443ba6b2f6ca8eaebe373bf4ebf PIDStablecoin \
  --chain 84532 --watch \
  --constructor-args $(cast abi-encode "constructor(address,address,bytes32,address,address,uint8)" \
    0x036CbD53842c5426634e7929541eC2318f3dCF7e \
    0xe12c657b5f6a6bc7ff862764fffb73c9c46397dd \
    0x533355f9260c93bdfa680bf7731175f8219c346c7c7d9f058b346f495e7249ae \
    0xc4eAb635B40bF49907375c3C7bd2495e3fDe79df \
    0xc4eAb635B40bF49907375c3C7bd2495e3fDe79df \
    6)
```

### 5. Security Hardening (for mainnet)
- Audit the decimal offset logic for rounding edge cases
- Consider adding a minimum withdrawal amount (PID dust could convert to 0 USDC)
- Multi-sig ownership for mainnet deployment
- Time-locked admin functions
