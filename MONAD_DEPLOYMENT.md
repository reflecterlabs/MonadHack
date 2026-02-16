# Monad Testnet Deployment Guide

## Overview
This guide covers deploying the PID Stablecoin protocol to Monad Testnet using Monday Trade as the AMM.

## New Deployer Account

**Address**: `0x576a3c2D28de18C846EAbf094C6bCfA897E353a1`
**Private Key**: `0xa22e9ace8af7bbe43fe984b913e9f0b601afcd8391d9f14a39ffd90e7eec953d`

## Step-by-Step Deployment Process

### Step 1: Fund the Deployer Account

You need to provide:

1. **MON (testnet gas token)**
   - Get from faucet: https://faucet.monad.xyz
   - Amount needed: 5-10 MON

2. **USDC (testnet)**
   - Address: `0x534b2f3A21130d7a60830c2Df862319e593943A3`
   - Get by swapping MON on Monday Trade: https://monday.trade/
   - Recommended amount: 100-500 testnet USDC

### Step 2: Deploy Contracts

Once funded, run:

```bash
cd contracts
source ../.env
forge script script/DeployMonadTestnet.s.sol --rpc-url $MONAD_TESTNET_RPC_URL --broadcast -vvvv
```

This will deploy:
1. `MondayTradeOracle` - Price oracle for Monday Trade
2. `PIDStablecoin` - The stablecoin contract

### Step 3: Mint PID Tokens

After deployment, deposit some USDC to mint PID:

```bash
export PID_ADDRESS=<deployed_pid_address>
export DEPOSIT_AMOUNT=100000000  # 100 USDC (6 decimals)

forge script script/DepositAndMint.s.sol --rpc-url $MONAD_TESTNET_RPC_URL --broadcast -vvvv
```

**Note**: Keep most of your USDC for liquidity! Only deposit a small amount initially.

### Step 4: Create Pool on Monday Trade

1. Go to https://monday.trade/
2. Connect your wallet (use the deployer account)
3. Create a new pool: PID/USDC
4. Add liquidity with:
   - PID tokens (from Step 3)
   - USDC (keep some reserve!)
5. **Save the pool address** - you'll need it for the next step

### Step 5: Configure Oracle

After creating the pool, configure the oracle:

```bash
export ORACLE_ADDRESS=<deployed_oracle_address>
export POOL_ADDRESS=<pool_address_from_monday_trade>
export PID_ADDRESS=<deployed_pid_address>

forge script script/ConfigurePool.s.sol --rpc-url $MONAD_TESTNET_RPC_URL --broadcast -vvvv
```

## Contract Addresses (After Deployment)

| Contract | Address | Description |
|----------|---------|-------------|
| USDC | `0x534b2f3A21130d7a60830c2Df862319e593943A3` | Circle testnet USDC (6 decimals) |
| MondayTradeOracle | `TBD` | Price oracle |
| PIDStablecoin | `TBD` | PID token contract |
| Monday Trade Pool | `TBD` | Created by user on Monday Trade |

## Configuration Summary

### Monad Testnet Settings
- **Chain ID**: 10143
- **RPC URL**: https://testnet-rpc.monad.xyz
- **Explorer**: https://testnet.monadvision.com
- **Faucet**: https://faucet.monad.xyz

### Deployed Contracts Location

After deployment, update this section with actual addresses:

```
ORACLE_ADDRESS=0x...
PID_ADDRESS=0x...
POOL_ADDRESS=0x...
```

## Using the Contracts

### Check Balances
```bash
# MON balance
cast balance 0x576a3c2D28de18C846EAbf094C6bCfA897E353a1 --rpc-url https://testnet-rpc.monad.xyz

# USDC balance
cast call 0x534b2f3A21130d7a60830c2Df862319e593943A3 "balanceOf(address)(uint256)" 0x576a3c2D28de18C846EAbf094C6bCfA897E353a1 --rpc-url https://testnet-rpc.monad.xyz

# PID balance
cast call <PID_ADDRESS> "balanceOf(address)(uint256)" 0x576a3c2D28de18C846EAbf094C6bCfA897E353a1 --rpc-url https://testnet-rpc.monad.xyz
```

### Check Protocol Stats
```bash
cast call <PID_ADDRESS> "getProtocolStats()(uint256,uint256,uint256,uint256,uint256,uint256)" --rpc-url https://testnet-rpc.monad.xyz
```

Returns: (totalSupply, usdcReserves, currentRate, marketPrice, deviation, feesCollected)

### Deposit USDC
```bash
cast send <PID_ADDRESS> "deposit(uint256)" 100000000 --private-key $PRIVATE_KEY --rpc-url https://testnet-rpc.monad.xyz
```

### Withdraw PID
```bash
cast send <PID_ADDRESS> "withdraw(uint256)" 100000000000000000000 --private-key $PRIVATE_KEY --rpc-url https://testnet-rpc.monad.xyz
```

## Troubleshooting

### RPC Timeout
If the public RPC is slow, you can use alternative endpoints:
- Alchemy: https://rpc1.monad.xyz (requires API key)
- Ankr: https://rpc.ankr.com/monad_testnet

### Gas Issues
Monad testnet uses very low gas fees. If transactions fail:
1. Check MON balance: `cast balance <address> --rpc-url <rpc>`
2. Try with higher gas limit: `--gas-limit 500000`

### Pool Not Found
If the oracle can't read the pool:
1. Verify pool address is correct
2. Check pool has liquidity on Monday Trade
3. Ensure oracle is configured with correct token order

## Important Notes

1. **Keep reserves**: Don't use all USDC for liquidity - keep some for the protocol reserves
2. **Testnet only**: These are testnet contracts, don't use real funds
3. **Pool creation**: You must manually create the pool on Monday Trade after deployment
4. **Oracle updates**: The oracle reads from Monday Trade pool reserves - these need to be updated periodically (can be done by calling `updateReserves` on the oracle)

## Next Steps After Deployment

1. ✅ Deploy contracts
2. ✅ Mint initial PID
3. ✅ Create Monday Trade pool
4. ✅ Configure oracle
5. 🔄 Monitor pool and update oracle reserves periodically
6. 🔄 Test deposit/withdraw/price updates
7. 🔄 Share contract addresses with the team
