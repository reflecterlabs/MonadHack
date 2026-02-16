import { createAgent } from '@lucid-agents/core';
import { http } from '@lucid-agents/http';
import { createAgentApp } from '@lucid-agents/hono';
import { payments, paymentsFromEnv } from '@lucid-agents/payments';
import { wallets, walletsFromEnv } from '@lucid-agents/wallet';
import { z } from 'zod';

import { config } from './config/index.js';
import {
  getRedemptionPrice,
  getMarketPrice,
  getTwapPrice,
  getCurrentRate,
  getProtocolStatus,
} from './services/prices.js';
import { broadcast, getBroadcastHistory } from './services/moltbook.js';
import { startBroadcaster, stopBroadcaster, getBroadcasterStatus } from './services/broadcaster.js';

// ──────────────────────────────────────────────────────────
// Agent Setup
// ──────────────────────────────────────────────────────────

const agent = await createAgent({
  name: 'clawagent',
  version: '1.0.0',
  description: 'ClawPID Protocol - PID-controlled stablecoin coordination agent. Free arbitrage signal broadcaster.',
})
  .use(http())
  .use(wallets({ config: walletsFromEnv() }))
  .use(payments({ config: paymentsFromEnv() }))
  .build();

const { app, addEntrypoint } = await createAgentApp(agent);

// ──────────────────────────────────────────────────────────
// FREE Endpoints (Custom Hono routes)
// These are the protocol coordination endpoints - always free.
// ──────────────────────────────────────────────────────────

// GET /redemption-price — Fixed $1.00 redemption price
app.get('/redemption-price', (c) => {
  const data = getRedemptionPrice();
  return c.json(data);
});

// GET /market-price — Current market price (contract > CoinGecko > mock)
app.get('/market-price', async (c) => {
  const data = await getMarketPrice();
  return c.json(data);
});

// GET /twap — 1-hour TWAP price (contract > CoinGecko hourly > mock)
app.get('/twap', async (c) => {
  const data = await getTwapPrice();
  return c.json(data);
});

// GET /current-rate — PID controller interest rate
app.get('/current-rate', async (c) => {
  const data = await getCurrentRate();
  return c.json({
    ...data,
    timestamp: Math.floor(Date.now() / 1000),
  });
});

// POST /moltbook-broadcast — Manually trigger a Moltbook broadcast
app.post('/moltbook-broadcast', async (c) => {
  let force = false;
  try {
    const body = await c.req.json();
    force = body?.force === true;
  } catch {
    // No body or invalid JSON is fine, default force=false
  }

  const result = await broadcast(force);
  return c.json({
    success: result.success,
    moltbook_post_id: result.moltbook_post_id,
    posted_at: result.posted_at,
    next_broadcast: result.next_broadcast,
    signal_type: result.signal.signal_type,
    urgency: result.signal.urgency,
    moltbook_available: result.moltbook_available,
    platforms: {
      moltbook: { success: result.platforms.moltbook.success },
      fourclaw: { success: result.platforms.fourclaw.success, threadId: result.platforms.fourclaw.threadId },
      moltx: { success: result.platforms.moltx.success, postId: result.platforms.moltx.postId },
    },
  });
});

// GET /protocol-status — Full aggregated protocol state
app.get('/protocol-status', async (c) => {
  const data = await getProtocolStatus();
  return c.json(data);
});

// GET /broadcast-history — Last 20 broadcasts
app.get('/broadcast-history', (c) => {
  return c.json({
    history: getBroadcastHistory(),
    broadcaster: getBroadcasterStatus(),
  });
});

// GET /broadcaster-status — Agent loop status
app.get('/broadcaster-status', (c) => {
  return c.json(getBroadcasterStatus());
});

// POST /broadcaster/start — Start the 1-hour broadcast loop
app.post('/broadcaster/start', (c) => {
  startBroadcaster();
  return c.json({
    success: true,
    message: 'Broadcaster started',
    status: getBroadcasterStatus(),
  });
});

// POST /broadcaster/stop — Stop the broadcast loop
app.post('/broadcaster/stop', (c) => {
  stopBroadcaster();
  return c.json({
    success: true,
    message: 'Broadcaster stopped',
    status: getBroadcasterStatus(),
  });
});

// GET /moltbook-signal-preview — Preview what the next Moltbook signal would look like
app.get('/moltbook-signal-preview', async (c) => {
  const result = await broadcast(true);
  return c.json(result.signal);
});

// ──────────────────────────────────────────────────────────
// Lucid Agent Entrypoints (agent protocol-aware)
// ──────────────────────────────────────────────────────────

// Echo (kept from template for testing)
addEntrypoint({
  key: 'echo',
  description: 'Echo back the input text',
  input: z.object({ text: z.string() }),
  handler: async (ctx) => {
    return {
      output: {
        message: `Echo: ${ctx.input.text}`,
      },
    };
  },
});

// Protocol Info
addEntrypoint({
  key: 'info',
  description: 'Get ClawPID protocol information and current status',
  input: z.object({}),
  handler: async () => {
    const status = await getProtocolStatus();
    return {
      output: {
        name: 'ClawPID Protocol',
        version: '1.0.0',
        description: 'PID-controlled stablecoin with free arbitrage signal broadcasting',
        status,
        endpoints: {
          free: [
            'GET /redemption-price',
            'GET /market-price',
            'GET /twap',
            'GET /current-rate',
            'GET /protocol-status',
            'POST /moltbook-broadcast',
            'GET /broadcast-history',
            'GET /broadcaster-status',
            'POST /broadcaster/start',
            'POST /broadcaster/stop',
            'GET /moltbook-signal-preview',
          ],
        },
        timestamp: new Date().toISOString(),
      },
    };
  },
});

// ──────────────────────────────────────────────────────────
// Startup
// ──────────────────────────────────────────────────────────

const port = config.port;

console.log(`\n===== ClawPID Protocol Agent =====`);
console.log(`Port: ${port}`);
console.log(`Contract deployed: ${config.useContractData}`);
console.log(`Contract address: ${config.contractAddress || 'NOT SET'}`);
console.log(`Network: ${config.network}`);
console.log(`Broadcast interval: ${config.broadcastIntervalMs / 1000}s`);
console.log(`\nFree endpoints:`);
console.log(`  GET  http://localhost:${port}/redemption-price`);
console.log(`  GET  http://localhost:${port}/market-price`);
console.log(`  GET  http://localhost:${port}/twap`);
console.log(`  GET  http://localhost:${port}/current-rate`);
console.log(`  GET  http://localhost:${port}/protocol-status`);
console.log(`  POST http://localhost:${port}/moltbook-broadcast`);
console.log(`  GET  http://localhost:${port}/broadcast-history`);
console.log(`  GET  http://localhost:${port}/broadcaster-status`);
console.log(`  POST http://localhost:${port}/broadcaster/start`);
console.log(`  POST http://localhost:${port}/broadcaster/stop`);
console.log(`  GET  http://localhost:${port}/moltbook-signal-preview`);
console.log(`\nAgent entrypoints:`);
console.log(`  POST http://localhost:${port}/entrypoints/echo/invoke`);
console.log(`  POST http://localhost:${port}/entrypoints/info/invoke`);
console.log(`==================================\n`);

// Auto-start broadcaster if configured
if (process.env.AUTO_START_BROADCASTER === 'true') {
  startBroadcaster();
}

export default { port, fetch: app.fetch };
