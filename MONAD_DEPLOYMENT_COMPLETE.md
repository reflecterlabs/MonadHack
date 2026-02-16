# Monad Testnet Deployment - COMPLETE

## Deployment Summary

**Date**: 2026-02-16
**Network**: Monad Testnet (Chain ID: 10143)
**Deployer**: `0xc4eAb635B40bF49907375c3C7bd2495e3fDe79df`

---

## Deployed Contracts

| Contract | Address | Description |
|----------|---------|-------------|
| **MockUSDC** | `0x98a0ccccc5f6d644d476e21d9a6f10dea6682334` | Mock USDC token (6 decimals) |
| **MondayTradeOracle** | `0xf47f93d0bf983e7234422e02da3bdfd429c566a8` | Price oracle for Monday Trade |
| **PIDStablecoin** | `0x3756fbc5c40c991e11242bde905a8532facb67af` | PID stablecoin (18 decimals) |

---

## Current Balances

**Deployer Account**: `0xc4eAb635B40bF49907375c3C7bd2495e3fDe79df`

| Token | Balance |
|-------|---------|
| **MON** | ~0.5 MON (used for gas) |
| **MockUSDC** | 9,000 mUSDC |
| **PID** | 999 PID |

---

## What Was Done

1. ✅ Deployed MockUSDC with 10,000 initial supply
2. ✅ Minted 10,000 mUSDC to deployer
3. ✅ Deployed MondayTradeOracle
4. ✅ Deployed PIDStablecoin
5. ✅ Deposited 1,000 mUSDC to mint 999 PID (0.1% fee = 1 mUSDC)
6. ✅ Retained 9,000 mUSDC for liquidity pool

---

## Next Steps: Create Pool on Monday Trade

### Step 1: Go to Monday Trade
- Website: https://monday.trade/
- Connect wallet with deployer account

### Step 2: Create Pool
- Create new pool: **PID/mUSDC**
- Token0: `0x3756fbc5c40c991e11242bde905a8532facb67af` (PID)
- Token1: `0x98a0ccccc5f6d644d476e21d9a6f10dea6682334` (mUSDC)
- Initial liquidity: Use ~4,500 mUSDC and ~500 PID

### Step 3: Configure Oracle
After creating the pool, run:

```bash
cd contracts
export PRIVATE_KEY=0x921df68dc961b40debfd63d20e6904329fbbe81f44170a1e793a1d88ee720bc0
export BASESCAN_API_KEY=placeholder
export ORACLE_ADDRESS=0xf47f93d0bf983e7234422e02da3bdfd429c566a8
export POOL_ADDRESS=<monday_trade_pool_address>
export PID_ADDRESS=0x3756fbc5c40c991e11242bde905a8532facb67af
export USDC_ADDRESS=0x98a0ccccc5f6d644d476e21d9a6f10dea6682334

forge script script/ConfigurePool.s.sol --rpc-url https://testnet-rpc.monad.xyz --broadcast -vvvv
```

---

## Contract Interaction Examples

### Check Balances
```bash
# Check USDC balance
cast call 0x98a0ccccc5f6d644d476e21d9a6f10dea6682334 "balanceOf(address)(uint256)" 0xc4eAb635B40bF49907375c3C7bd2495e3fDe79df --rpc-url https://testnet-rpc.monad.xyz

# Check PID balance
cast call 0x3756fbc5c40c991e11242bde905a8532facb67af "balanceOf(address)(uint256)" 0xc4eAb635B40bF49907375c3C7bd2495e3fDe79df --rpc-url https://testnet-rpc.monad.xyz

# Get protocol stats
cast call 0x3756fbc5c40c991e11242bde905a8532facb67af "getProtocolStats()(uint256,uint256,uint256,uint256,uint256,uint256)" --rpc-url https://testnet-rpc.monad.xyz
```

### Deposit more USDC
```bash
export PRIVATE_KEY=0x921df68dc961b40debfd63d20e6904329fbbe81f44170a1e793a1d88ee720bc0

# Approve USDC
cast send 0x98a0ccccc5f6d644d476e21d9a6f10dea6682334 "approve(address,uint256)" 0x3756fbc5c40c991e11242bde905a8532facb67af 1000000000 --private-key $PRIVATE_KEY --rpc-url https://testnet-rpc.monad.xyz

# Deposit 1000 mUSDC (1000000000 with 6 decimals)
cast send 0x3756fbc5c40c991e11242bde905a8532facb67af "deposit(uint256)" 1000000000 --private-key $PRIVATE_KEY --rpc-url https://testnet-rpc.monad.xyz
```

### Withdraw PID
```bash
# Withdraw 500 PID (500 * 1e18)
cast send 0x3756fbc5c40c991e11242bde905a8532facb67af "withdraw(uint256)" 500000000000000000000 --private-key $PRIVATE_KEY --rpc-url https://testnet-rpc.monad.xyz
```

---

## Transaction Details

All deployment transactions are saved in:
`/contracts/broadcast/DeployMonadTestnet.s.sol/10143/run-latest.json`

---

## Explorer Links

View contracts on Monad Testnet Explorer:
- https://testnet.monadvision.com/address/0x98a0ccccc5f6d644d476e21d9a6f10dea6682334 (MockUSDC)
- https://testnet.monadvision.com/address/0xf47f93d0bf983e7234422e02da3bdfd429c566a8 (MondayTradeOracle)
- https://testnet.monadvision.com/address/0x3756fbc5c40c991e11242bde905a8532facb67af (PIDStablecoin)

---

## Important Notes

1. **MockUSDC**: This is a test token minted by the deployer. It has no real value.
2. **Liquidity**: Keep at least 4,000-5,000 mUSDC for the Monday Trade pool.
3. **Gas**: Monitor MON balance - each transaction costs ~0.001-0.01 MON.
4. **Pool Creation**: Monday Trade pool must be created manually via their UI.
5. **Oracle**: Must be configured with the pool address after pool creation.

---

## Need More USDC?

If you need more MockUSDC for testing:

```bash
export PRIVATE_KEY=0x921df68dc961b40debfd63d20e6904329fbbe81f44170a1e793a1d88ee720bc0

# Mint 10,000 more mUSDC to deployer
cast send 0x98a0ccccc5f6d644d476e21d9a6f10dea6682334 "mint(address,uint256)" 0xc4eAb635B40bF49907375c3C7bd2495e3fDe79df 10000000000 --private-key $PRIVATE_KEY --rpc-url https://testnet-rpc.monad.xyz
```

---

## Status: ✅ DEPLOYMENT COMPLETE

All core contracts are deployed and operational. Ready for Monday Trade pool creation!
