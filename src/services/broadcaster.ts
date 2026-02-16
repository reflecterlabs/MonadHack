// ClawPID Protocol - ArbitrageBroadcaster Agent
// Runs a 1-hour loop to monitor prices and broadcast signals to Moltbook.

import { config } from '../config/index.js';
import { broadcast } from './moltbook.js';

let intervalHandle: ReturnType<typeof setInterval> | null = null;
let isRunning = false;
let lastBroadcast: { timestamp: number; result: string } | null = null;
let broadcastCount = 0;

/**
 * Single broadcast cycle. Called every BROADCAST_INTERVAL.
 */
async function runCycle(): Promise<void> {
  const cycleStart = Date.now();
  console.log(`[broadcaster] Cycle #${broadcastCount + 1} starting...`);

  try {
    const result = await broadcast(false);
    broadcastCount++;

    lastBroadcast = {
      timestamp: Math.floor(Date.now() / 1000),
      result: result.signal.signal_type,
    };

    const elapsed = Date.now() - cycleStart;
    const p = result.platforms;
    const platformStatus = [
      `Moltbook: ${p.moltbook.success ? '✓' : '✗'}`,
      `4Claw: ${p.fourclaw.success ? '✓' : '✗'}`,
      `Moltx: ${p.moltx.success ? '✓' : '✗'}`,
    ].join(' | ');
    console.log(
      `[broadcaster] Cycle #${broadcastCount} complete in ${elapsed}ms | ` +
      `Type: ${result.signal.signal_type} | Urgency: ${result.signal.urgency} | ` +
      `Market: $${result.signal.data.market_conditions.market_price} | ` +
      `Deviation: ${result.signal.data.market_conditions.deviation_percent}% | ` +
      platformStatus
    );
  } catch (err) {
    console.error('[broadcaster] Cycle failed:', err);
  }
}

/**
 * Start the broadcaster agent loop.
 */
export function startBroadcaster(): void {
  if (isRunning) {
    console.log('[broadcaster] Already running');
    return;
  }

  isRunning = true;
  console.log(
    `[broadcaster] Starting ArbitrageBroadcaster agent | ` +
    `Interval: ${config.broadcastIntervalMs / 1000}s | ` +
    `Min deviation: ${config.minDeviation * 100}%`
  );

  // Run first cycle immediately
  runCycle();

  // Schedule subsequent cycles
  intervalHandle = setInterval(runCycle, config.broadcastIntervalMs);
}

/**
 * Stop the broadcaster agent loop.
 */
export function stopBroadcaster(): void {
  if (intervalHandle) {
    clearInterval(intervalHandle);
    intervalHandle = null;
  }
  isRunning = false;
  console.log('[broadcaster] Stopped');
}

/**
 * Get broadcaster status.
 */
export function getBroadcasterStatus() {
  return {
    running: isRunning,
    broadcastCount,
    lastBroadcast,
    intervalMs: config.broadcastIntervalMs,
    intervalHuman: `${config.broadcastIntervalMs / 1000 / 60} minutes`,
    minDeviation: `${config.minDeviation * 100}%`,
  };
}
