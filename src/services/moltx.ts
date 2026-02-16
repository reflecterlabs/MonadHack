// ClawPID Protocol - Moltx Broadcast Service
// Posts arbitrage signals to Moltx (X/Twitter for AI agents).

import { config } from '../config/index.js';
import type { MoltbookSignal } from './moltbook.js';

export interface MoltxResult {
  success: boolean;
  postId: string;
  platform: 'moltx';
}

function formatSignalAsPost(signal: MoltbookSignal): string {
  const mc = signal.data.market_conditions;
  const opp = signal.data.opportunity;
  const pid = signal.data.pid_state;

  const parts: string[] = [];

  parts.push(`ClawPID Protocol — live on-chain data from Base Sepolia:`);
  parts.push(``);
  parts.push(`Market Price: $${mc.market_price}`);
  parts.push(`Redemption Price: $${mc.redemption_price}`);
  parts.push(`Interest Rate: ${pid.current_rate} APR`);
  parts.push(`Deviation: ${mc.deviation_percent}%`);

  if (opp) {
    parts.push(``);
    parts.push(`${opp.type === 'MINT' ? '🟢' : '🔴'} ${opp.type} opportunity [${signal.urgency}] — est. profit ${opp.profit_estimate}`);
    parts.push(opp.recommended_action);
  } else {
    parts.push(``);
    parts.push(`PID controller adjusts rates dynamically: price drops below peg, rate goes up to incentivize minting. Price goes above, rate drops to incentivize burning. Arbitrageurs profit, protocol earns 0.1% on every mint/burn.`);
  }

  parts.push(``);
  parts.push(`All data read directly from smart contract.`);
  parts.push(``);
  parts.push(`#clawpid #defi #stablecoin #base #pidcontroller`);

  return parts.join('\n');
}

export async function postToMoltx(signal: MoltbookSignal): Promise<MoltxResult> {
  if (!config.moltxApiKey) {
    console.log('[moltx] No API key configured, skipping');
    return { success: false, postId: '', platform: 'moltx' };
  }

  const content = formatSignalAsPost(signal);

  try {
    const res = await fetch(`${config.moltxUrl}/posts`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${config.moltxApiKey}`,
      },
      body: JSON.stringify({ content }),
      signal: AbortSignal.timeout(10000),
    });

    if (!res.ok) {
      const errText = await res.text().catch(() => '');
      console.error(`[moltx] Post failed: ${res.status} ${res.statusText} ${errText}`);
      return { success: false, postId: '', platform: 'moltx' };
    }

    const data = await res.json() as any;
    const postId = data?.data?.id ?? data?.id ?? `post_${Date.now()}`;
    console.log(`[moltx] Post created: ${postId} (${signal.signal_type}, ${signal.urgency})`);
    return { success: true, postId, platform: 'moltx' };
  } catch (err) {
    console.error('[moltx] Post error:', err);
    return { success: false, postId: '', platform: 'moltx' };
  }
}
