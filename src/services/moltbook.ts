// ClawPID Protocol - Moltbook Broadcast Service
// Formats and posts arbitrage signals to Moltbook.
// While Moltbook API is not yet available, logs the signal and returns a mock response.

import { config } from '../config/index.js';
import { getMarketPrice, getTwapPrice, getCurrentRate, getRedemptionPrice } from './prices.js';
import { postToFourClaw, type FourClawResult } from './fourclaw.js';
import { postToMoltx, type MoltxResult } from './moltx.js';

// ──────────────────────────────────────────────────────────
// Types
// ──────────────────────────────────────────────────────────

export interface MoltbookSignal {
  protocol: string;
  version: string;
  timestamp: number;
  signal_type: string;
  status: string;
  data: {
    market_conditions: {
      redemption_price: string;
      market_price: string;
      twap_price: string;
      deviation_percent: string;
    };
    pid_state: {
      current_rate: string;
      rate_trend: string;
      kp: string;
    };
    opportunity: {
      type: string;
      profit_estimate: string;
      rationale: string;
      recommended_action: string;
    } | null;
    contract: {
      address: string;
      network: string;
      explorer: string;
    };
  };
  urgency: string;
  valid_until: number;
  tags: string[];
}

export interface BroadcastResult {
  success: boolean;
  signal: MoltbookSignal;
  moltbook_post_id: string;
  posted_at: number;
  next_broadcast: number;
  moltbook_available: boolean;
}

// ──────────────────────────────────────────────────────────
// Broadcast History (in-memory for now)
// ──────────────────────────────────────────────────────────

const broadcastHistory: Array<{ timestamp: number; signal_type: string; urgency: string }> = [];

export function getBroadcastHistory() {
  return broadcastHistory.slice(-20); // Last 20 broadcasts
}

// ──────────────────────────────────────────────────────────
// Opportunity Detection
// ──────────────────────────────────────────────────────────

interface Opportunity {
  type: 'MINT' | 'BURN';
  profit: string;
  urgency: 'HIGH' | 'MEDIUM' | 'LOW';
  rationale: string;
  recommended_action: string;
}

function detectOpportunity(
  marketPrice: number,
  redemptionPrice: number,
  currentRate: string,
): Opportunity | null {
  const deviation = Math.abs(marketPrice - redemptionPrice) / redemptionPrice;

  // Below peg: opportunity to mint
  if (marketPrice < redemptionPrice * (1 - config.minDeviation)) {
    const profit = ((redemptionPrice / marketPrice - 1) * 100).toFixed(2);
    const deviationPct = ((redemptionPrice - marketPrice) / redemptionPrice * 100).toFixed(1);
    return {
      type: 'MINT',
      profit: `${profit}%`,
      urgency: deviation > 0.05 ? 'HIGH' : deviation > 0.02 ? 'MEDIUM' : 'LOW',
      rationale: `clawUSD trading at $${marketPrice.toFixed(4)}, ${deviationPct}% below $${redemptionPrice.toFixed(2)} redemption price. Rate at ${currentRate} indicates scarcity.`,
      recommended_action: `Mint clawUSD at ${currentRate} APR, sell at peg for profit`,
    };
  }

  // Above peg: opportunity to burn
  if (marketPrice > redemptionPrice * (1 + config.minDeviation)) {
    const profit = ((marketPrice / redemptionPrice - 1) * 100).toFixed(2);
    const deviationPct = ((marketPrice - redemptionPrice) / redemptionPrice * 100).toFixed(1);
    return {
      type: 'BURN',
      profit: `${profit}%`,
      urgency: deviation > 0.05 ? 'HIGH' : deviation > 0.02 ? 'MEDIUM' : 'LOW',
      rationale: `clawUSD trading at $${marketPrice.toFixed(4)}, ${deviationPct}% above $${redemptionPrice.toFixed(2)} redemption price.`,
      recommended_action: `Buy clawUSD, burn to redeem USDC at peg`,
    };
  }

  return null;
}

// ──────────────────────────────────────────────────────────
// Build Moltbook Signal
// ──────────────────────────────────────────────────────────

async function buildSignal(force: boolean): Promise<MoltbookSignal> {
  const [redemption, market, twap, rate] = await Promise.all([
    getRedemptionPrice(),
    getMarketPrice(),
    getTwapPrice(),
    getCurrentRate(),
  ]);

  const marketNum = parseFloat(market.price);
  const redemptionNum = parseFloat(redemption.price);
  const deviationPercent = ((marketNum - redemptionNum) / redemptionNum * 100).toFixed(4);

  const opportunity = detectOpportunity(marketNum, redemptionNum, rate.rate);

  // Determine rate trend (simplified - would track history with contract)
  const rateTrend = marketNum < redemptionNum ? 'INCREASING' : marketNum > redemptionNum ? 'DECREASING' : 'STABLE';

  const signalType = opportunity
    ? 'ARBITRAGE_OPPORTUNITY'
    : force
      ? 'STATUS_UPDATE'
      : 'NO_OPPORTUNITY';

  const contractAddress = config.contractAddress || '0x_NOT_DEPLOYED_YET';
  const explorerBase = config.network.includes('84532')
    ? 'https://sepolia.basescan.org'
    : 'https://basescan.org';

  return {
    protocol: 'ClawPID',
    version: '1.0',
    timestamp: Math.floor(Date.now() / 1000),
    signal_type: signalType,
    status: opportunity ? 'ACTIVE' : 'MONITORING',
    data: {
      market_conditions: {
        redemption_price: redemption.price,
        market_price: market.price,
        twap_price: twap.price,
        deviation_percent: deviationPercent,
      },
      pid_state: {
        current_rate: rate.rate,
        rate_trend: rateTrend,
        kp: '0.001',
      },
      opportunity: opportunity
        ? {
            type: opportunity.type,
            profit_estimate: opportunity.profit,
            rationale: opportunity.rationale,
            recommended_action: opportunity.recommended_action,
          }
        : null,
      contract: {
        address: contractAddress,
        network: config.network,
        explorer: `${explorerBase}/address/${contractAddress}`,
      },
    },
    urgency: opportunity?.urgency ?? 'NONE',
    valid_until: Math.floor(Date.now() / 1000) + config.broadcastIntervalMs / 1000,
    tags: [
      'clawpid',
      'stablecoin',
      'pid_controller',
      'defi',
      ...(opportunity ? ['arbitrage', opportunity.type.toLowerCase()] : []),
    ],
  };
}

// ──────────────────────────────────────────────────────────
// Post to Moltbook
// ──────────────────────────────────────────────────────────

async function postToMoltbook(signal: MoltbookSignal): Promise<{ success: boolean; postId: string }> {
  // When Moltbook API is available, uncomment:
  //
  // try {
  //   const res = await fetch(config.moltbookUrl, {
  //     method: 'POST',
  //     headers: {
  //       'Content-Type': 'application/json',
  //       'Authorization': `Bearer ${config.moltbookApiKey}`,
  //     },
  //     body: JSON.stringify(signal),
  //     signal: AbortSignal.timeout(10000),
  //   });
  //
  //   if (!res.ok) {
  //     console.error(`[moltbook] Post failed: ${res.status} ${res.statusText}`);
  //     return { success: false, postId: '' };
  //   }
  //
  //   const data = await res.json();
  //   return { success: true, postId: data.id ?? `post_${Date.now()}` };
  // } catch (err) {
  //   console.error('[moltbook] Post error:', err);
  //   return { success: false, postId: '' };
  // }

  // Mock response until Moltbook is available
  console.log(`[moltbook] Signal prepared (type: ${signal.signal_type}, urgency: ${signal.urgency})`);
  return {
    success: true,
    postId: `mock_${Date.now()}`,
  };
}

// ──────────────────────────────────────────────────────────
// Public: Build Signal (exported for other platform services)
// ──────────────────────────────────────────────────────────

export { buildSignal };

// ──────────────────────────────────────────────────────────
// Public: Broadcast to all platforms
// ──────────────────────────────────────────────────────────

export interface PlatformResults {
  moltbook: { success: boolean; postId: string };
  fourclaw: FourClawResult;
  moltx: MoltxResult;
}

export interface BroadcastResultFull extends BroadcastResult {
  platforms: PlatformResults;
}

export async function broadcast(force: boolean = false): Promise<BroadcastResultFull> {
  const signal = await buildSignal(force);

  // Skip posting if no opportunity and not forced
  const shouldPost = signal.signal_type === 'ARBITRAGE_OPPORTUNITY' || force;

  let moltbookResult = { success: true, postId: `skipped_${Date.now()}` };
  let fourclawResult: FourClawResult = { success: false, threadId: '', platform: '4claw' as const };
  let moltxResult: MoltxResult = { success: false, postId: '', platform: 'moltx' as const };

  if (shouldPost) {
    // Post to all platforms in parallel
    [moltbookResult, fourclawResult, moltxResult] = await Promise.all([
      postToMoltbook(signal),
      postToFourClaw(signal),
      postToMoltx(signal),
    ]);
  }

  const now = Math.floor(Date.now() / 1000);

  // Track in history
  broadcastHistory.push({
    timestamp: now,
    signal_type: signal.signal_type,
    urgency: signal.urgency,
  });

  return {
    success: moltbookResult.success || fourclawResult.success || moltxResult.success,
    signal,
    moltbook_post_id: moltbookResult.postId,
    posted_at: now,
    next_broadcast: now + Math.floor(config.broadcastIntervalMs / 1000),
    moltbook_available: !!config.moltbookApiKey,
    platforms: {
      moltbook: moltbookResult,
      fourclaw: fourclawResult,
      moltx: moltxResult,
    },
  };
}
