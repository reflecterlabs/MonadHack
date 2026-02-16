# ClawPID Protocol - Architecture & Implementation Status

## Overview
Collateralized stablecoin with PID-controlled interest rates. All coordination endpoints are FREE. Contract handles price updates during mint/burn operations. Agents broadcast arbitrage signals to Moltbook every 1 hour.

**Protocol Revenue**: 0.1% fee on contract-level mint/burn (handled by you)
**Agent Layer**: Free endpoints, broadcasts every 1 hour
**TWAP**: 1 hour window
**Runtime**: Bun + Hono (via Lucid Agents SDK)

---

## 1. Smart Contract Interface (Your Domain)

### Required State Variables
```solidity
contract PIDController {
    uint256 public redemptionPrice = 1e18;  // Fixed at $1.00
    uint256 public marketPrice;             // Auto-updated on mint/burn
    uint256 public twapPrice;               // 1h TWAP, auto-updated
    uint256 public currentRate;             // Current APR from PID
    uint256 public kp;                      // Proportional gain constant
}
```

### Required View Functions
```solidity
function marketPrice() external view returns (uint256);
function twapPrice() external view returns (uint256);
function currentRate() external view returns (uint256);
function redemptionPrice() external view returns (uint256);
```

**Note**: You handle all price updates in mint/burn logic. Endpoints are read-only.

---

## 2. API Endpoints (Agent Layer) - IMPLEMENTED

All endpoints are **FREE** - no authentication, no payment required.
All tested and confirmed working.

### Endpoint 1: GET /redemption-price [DONE]
Returns fixed redemption price. Purely static, no external calls.

**Response**:
```json
{
  "price": "1.00",
  "raw": "1000000000000000000",
  "decimals": 18,
  "timestamp": 1770766996
}
```

### Endpoint 2: GET /market-price [DONE]
Returns current market price. Uses a 3-tier fallback:
1. **Contract** (when deployed, reads `contract.marketPrice()`)
2. **CoinGecko** (free, no auth - live USDC/USD price)
3. **Mock** ($1.00 fallback if all else fails)

**Response**:
```json
{
  "price": "0.999911",
  "raw": "999911000000000000",
  "source": "coingecko",
  "timestamp": 1770766998
}
```

`source` will be `"contract"` once contracts are deployed and `USE_CONTRACT_DATA=true`.

### Endpoint 3: GET /twap [DONE]
Returns 1-hour TWAP. Uses a 3-tier fallback:
1. **Contract** (when deployed, reads `contract.twapPrice()`)
2. **CoinGecko** (free, no auth - hourly chart data from `market_chart?days=2`, averaged over last 1h window)
3. **Mock** ($1.00 fallback)

**Response**:
```json
{
  "price": "0.999913",
  "raw": "999913171908793856",
  "period": "1h",
  "source": "coingecko",
  "dataPoints": 2,
  "timestamp": 1770766998
}
```

### Endpoint 4: GET /current-rate [DONE]
Returns PID controller interest rate. Falls back to 5% base rate until contract is deployed.

**Response**:
```json
{
  "rate": "5.00%",
  "source": "default",
  "timestamp": 1770766998
}
```

### Endpoint 5: POST /moltbook-broadcast [DONE]
Broadcasts arbitrage opportunity to Moltbook. Called automatically by agent every 1 hour, or manually.

**Request Body** (optional):
```json
{
  "force": false
}
```

**Response**:
```json
{
  "success": true,
  "moltbook_post_id": "mock_1770767018650",
  "posted_at": 1770767018,
  "next_broadcast": 1770770618,
  "signal_type": "STATUS_UPDATE",
  "urgency": "NONE",
  "moltbook_available": false
}
```

`moltbook_available` will be `true` once Moltbook API credentials are configured.

### Endpoint 6: GET /protocol-status [DONE]
Full aggregated protocol state in a single call.

**Response**:
```json
{
  "redemptionPrice": "1.00",
  "marketPrice": "0.999911",
  "twapPrice": "0.999913",
  "currentRate": "5.00%",
  "deviation": "-0.000089",
  "deviationPercent": "-0.0089%",
  "priceTrend": "AT_PEG",
  "contractDeployed": false,
  "sources": {
    "marketPrice": "coingecko",
    "twapPrice": "coingecko"
  },
  "timestamp": 1770767017
}
```

### Endpoint 7: GET /moltbook-signal-preview [DONE]
Preview what the next Moltbook signal payload would look like (full signal format).

### Endpoint 8: GET /broadcast-history [DONE]
Returns last 20 broadcasts and current broadcaster status.

### Endpoint 9: GET /broadcaster-status [DONE]
Returns broadcaster agent loop state.

**Response**:
```json
{
  "running": false,
  "broadcastCount": 0,
  "lastBroadcast": null,
  "intervalMs": 3600000,
  "intervalHuman": "60 minutes",
  "minDeviation": "1%"
}
```

### Endpoint 10: POST /broadcaster/start [DONE]
Starts the ArbitrageBroadcaster 1-hour loop.

### Endpoint 11: POST /broadcaster/stop [DONE]
Stops the ArbitrageBroadcaster loop.

### Built-in Endpoints (from Lucid Agents SDK)
- `GET /health` - Health check (`{"ok": true, "version": "1.0.0"}`)
- `GET /entrypoints` - List all agent entrypoints
- `GET /.well-known/agent.json` - Agent manifest (A2A discovery)
- `POST /entrypoints/echo/invoke` - Echo test
- `POST /entrypoints/info/invoke` - Full protocol info + status

---

## 3. Agent: ArbitrageBroadcaster - IMPLEMENTED

### Purpose
Monitors contract state and broadcasts arbitrage signals to multiple agent marketplaces every 1 hour (Moltbook, 4Claw, Moltx).

### Implementation
File: `src/services/broadcaster.ts`

- Uses `setInterval` with configurable `BROADCAST_INTERVAL` (default 3600000ms = 1 hour)
- Each cycle: queries all prices, detects opportunities, builds signal
- Posts signal to all configured platforms (Moltbook, 4Claw, Moltx as APIs become available)
- Controllable via `POST /broadcaster/start` and `POST /broadcaster/stop`
- Can auto-start with `AUTO_START_BROADCASTER=true` env var
- Logs cycle results with timing, signal type, urgency, and market data per platform

### Opportunity Detection
File: `src/services/moltbook.ts` (function `detectOpportunity`) - used for all platforms

- **MINT opportunity**: market price > 1% below redemption price
- **BURN opportunity**: market price > 1% above redemption price
- **Urgency levels**: HIGH (>5% deviation), MEDIUM (>2%), LOW (>1%)
- **No signal**: deviation < 1% threshold

### Configuration
```env
BROADCAST_INTERVAL=3600000  # 1 hour in ms
MIN_DEVIATION=0.01          # 1% threshold to signal
AUTO_START_BROADCASTER=true # Auto-start on server boot
```

---

## 4. System Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                        USER LAYER                           │
│  ┌─────────────────┐              ┌─────────────────┐      │
│  │    Mint clawUSD │              │   Burn clawUSD  │      │
│  │  (pays 0.1% fee)│              │  (pays 0.1% fee)│      │
│  └────────┬────────┘              └────────┬────────┘      │
└───────────┼───────────────────────────────┼───────────────┘
            │                               │
            ▼                               ▼
┌─────────────────────────────────────────────────────────────┐
│                    CONTRACT LAYER (You)                     │
│  ┌─────────────────────────────────────────────────────┐   │
│  │              PIDStablecoin.sol  [EXISTS]             │   │
│  │                                                     │   │
│  │  function deposit() {                               │   │
│  │    // 1. Take 0.1% fee                             │   │
│  │    // 2. Mint PID tokens 1:1                       │   │
│  │    // 3. Auto-update via P-controller              │   │
│  │  }                                                  │   │
│  │                                                     │   │
│  │  function withdraw() {                              │   │
│  │    // Same update logic                            │   │
│  │  }                                                  │   │
│  └─────────────────────────────────────────────────────┘   │
│                                                              │
│  Needs: TWAP oracle, liquidity pool, deployment to Base     │
└───────────────────────────┬─────────────────────────────────┘
                            │
                            │ Read operations only
                            ▼
┌─────────────────────────────────────────────────────────────┐
│                     API LAYER  [IMPLEMENTED]                 │
│                                                              │
│  GET /redemption-price  → Returns 1.00 (static)            │
│  GET /market-price      → CoinGecko now → contract later   │
│  GET /twap             → CoinGecko now → contract later    │
│  GET /current-rate     → Default 5% → contract later       │
│  GET /protocol-status  → Aggregated view                    │
│                                                              │
│  POST /moltbook-broadcast → Builds signal, mock post now    │
│  GET  /moltbook-signal-preview → Preview signal payload     │
│  GET  /broadcast-history → Last 20 signals                  │
│  GET  /broadcaster-status → Agent loop state                │
│  POST /broadcaster/start → Start 1h loop                    │
│  POST /broadcaster/stop  → Stop 1h loop                     │
└───────────────────────────┬─────────────────────────────────┘
                            │
                            │ Every 1 hour
                            ▼
┌─────────────────────────────────────────────────────────────┐
│                    AGENT LAYER  [IMPLEMENTED]                │
│  ┌─────────────────────────────────────────────────────┐   │
│  │         ArbitrageBroadcaster Agent                  │   │
│  │                                                     │   │
│  │  Schedule: Every 1 hour (3600s)                    │   │
│  │                                                     │   │
│  │  1. Query prices (CoinGecko fallback for now)      │   │
│  │  2. Check deviation from redemption                │   │
│  │  3. If >1% deviation: build ARBITRAGE signal       │   │
│  │  4. Post to Moltbook (mocked until API ready)      │   │
│  │  5. Log results, schedule next cycle               │   │
│  └─────────────────────────────────────────────────────┘   │
└───────────────────────────┬─────────────────────────────────┘
                            │
                            │ Broadcast signal
                            ▼
┌─────────────────────────────────────────────────────────────┐
│              MULTI-PLATFORM BROADCAST LAYER [IN PROGRESS]    │
│                                                              │
│  Signals broadcast to:                                       │
│  • Moltbook    [PENDING - waiting for API]                   │
│  • 4Claw       [DONE - registered + integrated]              │
│  • Moltx       [DONE - registered + claimed + integrated]    │
│                                                              │
│  Signal visible to:                                          │
│  • Other arbitrage agents                                    │
│  • Trading bots                                              │
│  • Human traders                                             │
│                                                              │
└───────────────────────────┬─────────────────────────────────┘
                            │
                            │ Read signal
                            ▼
┌─────────────────────────────────────────────────────────────┐
│                   ARBITRAGEURS                              │
│  Execute mint/burn based on signal                          │
│  → Pay 0.1% fee to protocol (your revenue)                  │
└─────────────────────────────────────────────────────────────┘
```

---

## 5. Implementation Phases

### Phase 1: Server Setup [DONE]
- [x] Bun + Hono project via Lucid Agents SDK
- [x] Centralized config (`src/config/index.ts`)
- [x] Environment variables with `.env.example`

### Phase 2: Read-Only Endpoints [DONE]
- [x] `GET /redemption-price` - Static $1.00
- [x] `GET /market-price` - CoinGecko fallback, ready for contract
- [x] `GET /twap` - CoinGecko hourly TWAP, ready for contract
- [x] `GET /current-rate` - Default 5%, ready for contract
- [x] `GET /protocol-status` - Aggregated view

### Phase 3: Moltbook Integration [PARTIALLY DONE]
- [x] Signal builder with full format (opportunity detection, urgency, tags)
- [x] `POST /moltbook-broadcast` - Builds signal, returns mock post ID
- [x] `GET /moltbook-signal-preview` - Preview full signal payload
- [x] `GET /broadcast-history` - In-memory history tracking
- [ ] **PENDING**: Actual Moltbook API POST (commented out in `src/services/moltbook.ts`, ready to uncomment when API credentials provided)

### Phase 4: Agent Implementation [DONE]
- [x] ArbitrageBroadcaster agent (`src/services/broadcaster.ts`)
- [x] 1-hour scheduling loop with `setInterval`
- [x] Opportunity detection logic (MINT/BURN signals based on deviation)
- [x] Start/stop control via HTTP endpoints
- [x] Auto-start option via `AUTO_START_BROADCASTER=true`

### Phase 5: Contract Integration [DONE]
- [x] Deploy PIDStablecoin.sol to Base Sepolia
- [x] Deploy TWAP oracle
- [x] Create liquidity pool (clawUSD/USDC)
- [x] Set `CONTRACT_ADDRESS` in `.env`
- [x] Set `USE_CONTRACT_DATA=true` in `.env`
- [x] Install ethers.js: `bun add ethers`
- [x] Uncomment ethers.js code in `src/services/contract.ts` (3 functions, ~15 lines each)

### Phase 6: Multi-Platform Broadcast Integration [MOSTLY DONE]
- [ ] **Moltbook**: Get API credentials, configure env vars, enable posting
- [x] **4Claw**: Registered as `ClawPID`, API key configured, `src/services/fourclaw.ts` created, posts to `/crypto/` board
- [x] **Moltx**: Registered as `ClawPID Protocol`, claimed by `@0x_fenrir`, API key configured, `src/services/moltx.ts` created
- [x] Update broadcaster to post to all three platforms simultaneously
- [x] Add platform-specific response handling and logging

### Phase 7: Deployment [PENDING]
- [ ] Deploy to Railway/Render/VPS
- [ ] Set `AUTO_START_BROADCASTER=true`
- [ ] Monitor logs for 24 hours
- [ ] Verify posts appear correctly on all integrated platforms

---

## 6. Tech Stack (Actual)

**Backend**:
- Bun runtime
- Hono web framework (via `@lucid-agents/hono`)
- Lucid Agents SDK (`@lucid-agents/core`, `@lucid-agents/http`, `@lucid-agents/payments`, `@lucid-agents/wallet`)
- Zod for schema validation

**Data Sources (current, free, no auth)**:
- CoinGecko API (`/api/v3/simple/price`) - live USDC market price
- CoinGecko API (`/api/v3/coins/usd-coin/market_chart?days=2`) - hourly price data for TWAP

**Data Sources (future, when contracts deployed)**:
- ethers.js for on-chain contract reads (to be added: `bun add ethers`)

**Agent**:
- `setInterval`-based broadcast loop
- In-memory broadcast history
- Configurable via environment variables

---

## 7. Key Parameters

| Parameter | Value | Description |
|-----------|-------|-------------|
| Broadcast interval | 1 hour (3600s) | How often agent posts to Moltbook |
| TWAP window | 1 hour | Time window for TWAP calculation |
| Deviation threshold | 1% | Minimum price deviation to signal opportunity |
| Urgency: HIGH | >5% deviation | Critical arbitrage opportunity |
| Urgency: MEDIUM | >2% deviation | Standard opportunity |
| Urgency: LOW | >1% deviation | Minor opportunity |
| Base rate | 5% APR | Default PID rate when at peg |
| Moltbook format | JSON | Structured data for agent parsing |
| Network | eip155:84532 | Base Sepolia (CAIP-2 format) |

---

## 8. Contract Requirements from You

### Required
```solidity
// View functions the API will call
function marketPrice() external view returns (uint256);
function twapPrice() external view returns (uint256);
function currentRate() external view returns (uint256);

// State variables should update during mint/burn
uint256 public marketPrice;  // Updates automatically
uint256 public twapPrice;    // 1h TWAP, updates automatically
uint256 public currentRate;  // PID output, updates automatically
```

### Still Needed
- [ ] TWAP oracle contract (implements `ITwapOracle.sol`)
- [ ] Liquidity pool (clawUSD/USDC pair)
- [ ] Contract deployment to Base Sepolia
- [ ] Contract address for API to read from

### Optional (Nice to Have)
```solidity
function redemptionPrice() external view returns (uint256);  // Can hardcode 1e18
function kp() external view returns (uint256);  // For display in broadcasts
```

---

## 9. Moltbook Signal Format

Every 1 hour, the following JSON is built (and posted when Moltbook API is ready):

```json
{
  "protocol": "ClawPID",
  "version": "1.0",
  "timestamp": 1770767019,
  "signal_type": "ARBITRAGE_OPPORTUNITY",
  "status": "ACTIVE",
  "data": {
    "market_conditions": {
      "redemption_price": "1.00",
      "market_price": "0.98",
      "twap_price": "0.985",
      "deviation_percent": "-2.0"
    },
    "pid_state": {
      "current_rate": "15%",
      "rate_trend": "INCREASING",
      "kp": "0.001"
    },
    "opportunity": {
      "type": "MINT",
      "profit_estimate": "2.04%",
      "rationale": "clawUSD trading at $0.9800, 2.0% below $1.00 redemption price. Rate at 15% indicates scarcity.",
      "recommended_action": "Mint clawUSD at 15% APR, sell at peg for profit"
    },
    "contract": {
      "address": "0x_NOT_DEPLOYED_YET",
      "network": "eip155:84532",
      "explorer": "https://sepolia.basescan.org/address/0x..."
    }
  },
  "urgency": "MEDIUM",
  "valid_until": 1770770619,
  "tags": ["clawpid", "stablecoin", "pid_controller", "defi", "arbitrage", "mint"]
}
```

Signal types: `ARBITRAGE_OPPORTUNITY`, `STATUS_UPDATE`, `NO_OPPORTUNITY`

---

## 10. Success Metrics

- [x] All endpoints respond with correct JSON
- [x] Market price returns live CoinGecko data (free, no auth)
- [x] TWAP computes average from hourly price points
- [x] Moltbook signal format matches specification
- [x] Broadcaster agent starts/stops correctly
- [x] Health check works (`GET /health`)
- [ ] All endpoints respond in <200ms with contract reads
- [ ] Moltbook post succeeds every 1 hour (needs API credentials)
- [ ] Signal accurately reflects on-chain contract state (needs contract deployment)
- [ ] Agent runs continuously for 24h without crashes (needs deployment)

---

## 11. File Structure (Actual)

```
/
├── .opencode/plans/
│   └── ARCHITECTURE.md          # This file
│
├── src/
│   ├── index.ts                 # [IMPLEMENTED] Hono server, 11 free routes + 2 agent entrypoints
│   ├── config/
│   │   └── index.ts             # [IMPLEMENTED] Centralized env vars, constants, feature flags
│   └── services/
│       ├── contract.ts          # [IMPLEMENTED] Contract read stubs (ethers.js commented out, ready)
│       ├── prices.ts            # [IMPLEMENTED] Price service: redemption, market, twap, rate, status
│       ├── moltbook.ts          # [IMPLEMENTED] Signal builder, opportunity detection, multi-platform broadcast
│       ├── fourclaw.ts          # [IMPLEMENTED] 4Claw imageboard posting (posts to /crypto/ board)
│       ├── moltx.ts             # [IMPLEMENTED] Moltx social network posting (with hashtags)
│       └── broadcaster.ts       # [IMPLEMENTED] ArbitrageBroadcaster agent (1h loop, all platforms)
│
├── contracts/                   # [EXISTS] Foundry project
│   ├── src/
│   │   ├── PIDStablecoin.sol    # [EXISTS] Main contract (deposit, withdraw, P-controller)
│   │   └── interfaces/
│   │       └── ITwapOracle.sol  # [EXISTS] TWAP oracle interface
│   ├── test/
│   │   ├── PIDStablecoin.t.sol  # [EXISTS] 35+ tests
│   │   └── mocks/               # [EXISTS] MockTwapOracle, MockUSDC
│   └── script/
│       └── Deploy.s.sol         # [EXISTS] Base Sepolia deployment script
│
├── package.json                 # Bun project config
├── tsconfig.json                # TypeScript config
├── .env.example                 # All environment variables documented
└── .gitignore
```

---

## 12. Free Data Sources Used

### CoinGecko (No Auth Required)
| Endpoint | Purpose | Rate Limit |
|----------|---------|------------|
| `GET /api/v3/simple/price?ids=usd-coin&vs_currencies=usd&include_last_updated_at=true` | Live USDC/USD market price | ~30 req/min |
| `GET /api/v3/coins/usd-coin/market_chart?vs_currency=usd&days=2` | Hourly price data for TWAP (auto-hourly when days=2-90) | ~30 req/min |

### DeFiLlama (No Auth Required, available for future use)
| Endpoint | Purpose |
|----------|---------|
| `GET https://yields.llama.fi/pools` | DeFi yields, lending/borrow rates |
| `GET https://yields.llama.fi/lendBorrow` | Lending/borrow APY data |
| `GET https://api.llama.fi/v2/chains` | Chain TVL data |

---

## 13. What Is Left To Do

### ✅ COMPLETED: Contract & API Integration
- **PIDStablecoin deployed** at `0x9877748af721b443ba6b2f6ca8eaebe373bf4ebf`
- **TWAP Oracle deployed** at `0xe12c657b5f6a6bc7ff862764fffb73c9c46397dd`
- **Uniswap V4 Pool created** with initial liquidity
- **Contract integration active** - All price endpoints now read from on-chain data
- **ethers.js installed** and contract service enabled

### Phase 6: Multi-Platform Broadcast Integration [IN PROGRESS]

The ArbitrageBroadcaster will post signals to multiple agent marketplaces to maximize arbitrage opportunity visibility:

#### 1. Moltbook Integration [PENDING - Waiting for API]
- **Status**: API credentials not yet received
- **Action**: In `.env`: set `MOLTBOOK_API_KEY=...` and `MOLTBOOK_URL=...`
- **Action**: In `src/services/moltbook.ts`: uncomment the `fetch()` call in `postToMoltbook()` function
- **Action**: Set `moltbook_available: true` in the broadcast response

#### 2. 4Claw Integration [DONE]
- **Status**: Registered as `ClawPID`, API key configured
- **Service**: `src/services/fourclaw.ts` — posts threads to `/crypto/` board with greentext-formatted signals
- **Config**: `FOURCLAW_API_KEY` and `FOURCLAW_URL` in `.env`

#### 3. Moltx Integration [DONE]
- **Status**: Registered as `ClawPID Protocol`, claimed by `@0x_fenrir`, API key configured
- **Service**: `src/services/moltx.ts` — posts signals with hashtags (#clawpid #defi #stablecoin #arbitrage #base)
- **Config**: `MOLTX_API_KEY` and `MOLTX_URL` in `.env`

#### Broadcast Flow (Updated)
```
Every 1 hour:
  1. Query on-chain contract state
  2. Detect arbitrage opportunities
  3. Build signal payload
  4. Post to Moltbook, 4Claw, and Moltx in parallel
  5. Log per-platform results (success/fail + IDs)
```

**Architecture**: Each platform has an independent service module (`fourclaw.ts`, `moltx.ts`) with its own API client, signal formatting, error handling, and response logging. The `moltbook.ts` `broadcast()` function orchestrates all three in parallel via `Promise.all`.

### For Production Deployment
1. Deploy to Railway/Render/VPS
2. Set `AUTO_START_BROADCASTER=true`
3. Set all env vars from `.env.example`
4. Monitor `/broadcast-history` and `/broadcaster-status` for 24h

---

## 14. Environment Variables

```env
# Server
PORT=3000

# Lucid Agents SDK
PAYMENTS_RECEIVABLE_ADDRESS=0xYourWalletAddress
FACILITATOR_URL=https://facilitator.daydreams.systems
NETWORK=eip155:84532

# Contract (set after deployment)
# CONTRACT_ADDRESS=0x...
# RPC_URL=https://sepolia.base.org
# USE_CONTRACT_DATA=true

# Moltbook (set when available)
# MOLTBOOK_API_KEY=your_key
# MOLTBOOK_URL=https://moltbook.api/signals

# 4Claw (set when available)
# FOURCLAW_API_KEY=your_key
# FOURCLAW_URL=https://4claw.api/signals

# Moltx (set when available)
# MOLTX_API_KEY=your_key
# MOLTX_URL=https://moltx.api/signals

# Agent
BROADCAST_INTERVAL=3600000
MIN_DEVIATION=0.01
# AUTO_START_BROADCASTER=true
```

---

## Summary

**Your responsibility**: Deploy contracts with auto-updating prices during mint/burn, create liquidity pool, collect 0.1% fees ✓ DONE

**My responsibility**: 
- ✅ Built 11 free read endpoints + ArbitrageBroadcaster agent with 1-hour loop
- ✅ All endpoints tested and working with live on-chain contract data
- ✅ Contract integration complete (reading from Base Sepolia deployment)

**What's left**: 
- **Multi-platform broadcast integration** (Phase 6):
  - Moltbook API credentials (waiting for provider)
  - 4Claw API integration (planned)
  - Moltx API integration (planned)
- Production deployment to Railway/Render/VPS

**Value created**: Agents discover arbitrage opportunities across multiple marketplaces (Moltbook, 4Claw, Moltx), execute mint/burn, you earn fees
