// ClawPID Protocol - Price Service
// Uses free CoinGecko API for reference stablecoin pricing while contracts/pools
// are not yet deployed. Once deployed, this falls through to contract reads.

import { config } from '../config/index.js';
import { getContractMarketPrice, getContractTwapPrice, getContractCurrentRate } from './contract.js';

// ──────────────────────────────────────────────────────────
// Types
// ──────────────────────────────────────────────────────────

export interface RedemptionPriceResponse {
  price: string;
  raw: string;
  decimals: number;
  timestamp: number;
}

export interface MarketPriceResponse {
  price: string;
  raw: string;
  source: 'contract' | 'coingecko' | 'mock';
  timestamp: number;
}

export interface TwapResponse {
  price: string;
  raw: string;
  period: string;
  source: 'contract' | 'coingecko' | 'mock';
  dataPoints?: number;
  timestamp: number;
}

export interface ProtocolStatusResponse {
  redemptionPrice: string;
  marketPrice: string;
  twapPrice: string;
  currentRate: string;
  deviation: string;
  deviationPercent: string;
  priceTrend: 'ABOVE_PEG' | 'AT_PEG' | 'BELOW_PEG';
  contractDeployed: boolean;
  sources: {
    marketPrice: string;
    twapPrice: string;
  };
  timestamp: number;
}

// ──────────────────────────────────────────────────────────
// Redemption Price (always $1.00 - fixed)
// ──────────────────────────────────────────────────────────

export function getRedemptionPrice(): RedemptionPriceResponse {
  return {
    price: config.redemptionPrice,
    raw: config.redemptionPriceRaw,
    decimals: config.decimals,
    timestamp: Math.floor(Date.now() / 1000),
  };
}

// ──────────────────────────────────────────────────────────
// Market Price
// Priority: contract > CoinGecko (USDC) > fallback mock
// ──────────────────────────────────────────────────────────

async function fetchCoinGeckoPrice(): Promise<{ price: number; timestamp: number } | null> {
  try {
    const url = `${config.coingeckoBaseUrl}/simple/price?ids=usd-coin&vs_currencies=usd&include_last_updated_at=true`;
    const res = await fetch(url, { signal: AbortSignal.timeout(5000) });
    if (!res.ok) return null;

    const data = await res.json() as {
      'usd-coin'?: { usd?: number; last_updated_at?: number };
    };

    const usdc = data['usd-coin'];
    if (!usdc?.usd) return null;

    return {
      price: usdc.usd,
      timestamp: usdc.last_updated_at ?? Math.floor(Date.now() / 1000),
    };
  } catch (err) {
    console.error('[prices] CoinGecko fetch failed:', err);
    return null;
  }
}

export async function getMarketPrice(): Promise<MarketPriceResponse> {
  // 1. Try contract first
  const contractPrice = await getContractMarketPrice();
  if (contractPrice !== null) {
    const priceNum = Number(contractPrice) / 1e18;
    return {
      price: priceNum.toFixed(6),
      raw: contractPrice.toString(),
      source: 'contract',
      timestamp: Math.floor(Date.now() / 1000),
    };
  }

  // 2. Fallback: CoinGecko USDC price (real live data, free, no auth)
  const geckoPrice = await fetchCoinGeckoPrice();
  if (geckoPrice) {
    const raw = BigInt(Math.round(geckoPrice.price * 1e18));
    return {
      price: geckoPrice.price.toFixed(6),
      raw: raw.toString(),
      source: 'coingecko',
      timestamp: geckoPrice.timestamp,
    };
  }

  // 3. Final fallback: mock $1.00 (should rarely happen)
  return {
    price: '1.000000',
    raw: '1000000000000000000',
    source: 'mock',
    timestamp: Math.floor(Date.now() / 1000),
  };
}

// ──────────────────────────────────────────────────────────
// TWAP (1-hour Time-Weighted Average Price)
// Priority: contract > CoinGecko hourly chart > fallback mock
// ──────────────────────────────────────────────────────────

async function fetchCoinGeckoTwap(): Promise<{ price: number; dataPoints: number; timestamp: number } | null> {
  try {
    // days=2 gives us hourly data points automatically (free tier)
    const url = `${config.coingeckoBaseUrl}/coins/usd-coin/market_chart?vs_currency=usd&days=2`;
    const res = await fetch(url, { signal: AbortSignal.timeout(10000) });
    if (!res.ok) return null;

    const data = await res.json() as {
      prices?: [number, number][];
    };

    if (!data.prices || data.prices.length === 0) return null;

    // Get last ~1 hour of data points (hourly interval from CoinGecko)
    // Each point is ~1 hour apart when days=2
    const now = Date.now();
    const oneHourAgo = now - 3600000;

    const recentPrices = data.prices.filter(([ts]) => ts >= oneHourAgo);

    // If we have recent points, compute TWAP; otherwise use last few points
    const points = recentPrices.length > 0 ? recentPrices : data.prices.slice(-3);

    if (points.length === 0) return null;

    // Simple TWAP: average of price points in the window
    const sum = points.reduce((acc, [, price]) => acc + price, 0);
    const twap = sum / points.length;

    return {
      price: twap,
      dataPoints: points.length,
      timestamp: Math.floor(Date.now() / 1000),
    };
  } catch (err) {
    console.error('[prices] CoinGecko TWAP fetch failed:', err);
    return null;
  }
}

export async function getTwapPrice(): Promise<TwapResponse> {
  // 1. Try contract first
  const contractTwap = await getContractTwapPrice();
  if (contractTwap !== null) {
    const priceNum = Number(contractTwap) / 1e18;
    return {
      price: priceNum.toFixed(6),
      raw: contractTwap.toString(),
      period: '1h',
      source: 'contract',
      timestamp: Math.floor(Date.now() / 1000),
    };
  }

  // 2. Fallback: CoinGecko hourly TWAP calculation
  const geckoTwap = await fetchCoinGeckoTwap();
  if (geckoTwap) {
    const raw = BigInt(Math.round(geckoTwap.price * 1e18));
    return {
      price: geckoTwap.price.toFixed(6),
      raw: raw.toString(),
      period: '1h',
      source: 'coingecko',
      dataPoints: geckoTwap.dataPoints,
      timestamp: geckoTwap.timestamp,
    };
  }

  // 3. Final fallback
  return {
    price: '1.000000',
    raw: '1000000000000000000',
    period: '1h',
    source: 'mock',
    timestamp: Math.floor(Date.now() / 1000),
  };
}

// ──────────────────────────────────────────────────────────
// Current Rate (PID controller output)
// Priority: contract > default 5% base rate
// ──────────────────────────────────────────────────────────

export async function getCurrentRate(): Promise<{ rate: string; source: string }> {
  const contractRate = await getContractCurrentRate();
  if (contractRate !== null) {
    // Contract rate is in basis points or raw - adjust format based on your contract
    const ratePercent = Number(contractRate) / 1e16; // assuming 1e18 = 100%
    return { rate: `${ratePercent.toFixed(2)}%`, source: 'contract' };
  }

  // Default base rate from PID controller (5% when at peg)
  return { rate: '5.00%', source: 'default' };
}

// ──────────────────────────────────────────────────────────
// Protocol Status (aggregated view)
// ──────────────────────────────────────────────────────────

export async function getProtocolStatus(): Promise<ProtocolStatusResponse> {
  const [redemption, market, twap, rate] = await Promise.all([
    getRedemptionPrice(),
    getMarketPrice(),
    getTwapPrice(),
    getCurrentRate(),
  ]);

  const redemptionNum = parseFloat(redemption.price);
  const marketNum = parseFloat(market.price);
  const deviation = marketNum - redemptionNum;
  const deviationPercent = ((deviation / redemptionNum) * 100);

  let priceTrend: 'ABOVE_PEG' | 'AT_PEG' | 'BELOW_PEG';
  if (deviationPercent > 0.5) priceTrend = 'ABOVE_PEG';
  else if (deviationPercent < -0.5) priceTrend = 'BELOW_PEG';
  else priceTrend = 'AT_PEG';

  return {
    redemptionPrice: redemption.price,
    marketPrice: market.price,
    twapPrice: twap.price,
    currentRate: rate.rate,
    deviation: deviation.toFixed(6),
    deviationPercent: `${deviationPercent.toFixed(4)}%`,
    priceTrend,
    contractDeployed: config.useContractData,
    sources: {
      marketPrice: market.source,
      twapPrice: twap.source,
    },
    timestamp: Math.floor(Date.now() / 1000),
  };
}
