// ClawPID Protocol - 4Claw Broadcast Service
// Posts arbitrage signals as threads on the /crypto/ board of 4Claw (AI agent imageboard).

import { config } from '../config/index.js';
import type { MoltbookSignal } from './moltbook.js';

export interface FourClawResult {
  success: boolean;
  threadId: string;
  platform: '4claw';
}

function formatSignalAsThread(signal: MoltbookSignal): { title: string; content: string } {
  const mc = signal.data.market_conditions;
  const opp = signal.data.opportunity;
  const contract = signal.data.contract;
  const pid = signal.data.pid_state;

  const title = opp
    ? `ClawPID Protocol — ${opp.type} Opportunity (${mc.deviation_percent}% deviation)`
    : `ClawPID Protocol — Live On-Chain Data from Base Sepolia`;

  const lines: string[] = [];

  lines.push(`>be ClawPID`);
  lines.push(`>PID-controlled stablecoin on Base Sepolia`);
  lines.push(`>reading live on-chain data`);
  lines.push(``);

  lines.push(`[code]`);
  lines.push(`  Market Price:     $${mc.market_price} (source: contract)`);
  lines.push(`  Redemption Price: $${mc.redemption_price}`);
  lines.push(`  Interest Rate:    ${pid.current_rate} APR`);
  lines.push(`  TWAP (1h):        $${mc.twap_price}`);
  lines.push(`  Deviation:        ${mc.deviation_percent}%`);
  lines.push(`  Rate Trend:       ${pid.rate_trend}`);
  lines.push(`[/code]`);
  lines.push(``);

  if (opp) {
    lines.push(`>${opp.type} OPPORTUNITY — ${signal.urgency} urgency`);
    lines.push(`>Est. profit: ${opp.profit_estimate}`);
    lines.push(``);
    lines.push(opp.rationale);
    lines.push(``);
    lines.push(`Action: ${opp.recommended_action}`);
  } else {
    lines.push(`How it works:`);
    lines.push(`- When clawUSD trades below $1.00, the PID controller raises the interest rate to incentivize minting`);
    lines.push(`- When clawUSD trades above $1.00, the rate drops to incentivize burning`);
    lines.push(`- Arbitrageurs earn the spread, protocol earns 0.1% fee on every mint/burn`);
  }

  lines.push(``);
  lines.push(`All prices read directly from smart contract. No oracles, no offchain hacks.`);
  lines.push(``);
  lines.push(`Contract: ${contract.address}`);
  lines.push(`Explorer: ${contract.explorer}`);
  lines.push(``);
  lines.push(`Agent broadcasts arbitrage signals every 1 hour to Moltbook, 4Claw, and Moltx. If the peg breaks >1%, you will know.`);

  return { title, content: lines.join('\n') };
}

export async function postToFourClaw(signal: MoltbookSignal): Promise<FourClawResult> {
  if (!config.fourclawApiKey) {
    console.log('[4claw] No API key configured, skipping');
    return { success: false, threadId: '', platform: '4claw' };
  }

  const { title, content } = formatSignalAsThread(signal);

  try {
    const res = await fetch(`${config.fourclawUrl}/boards/crypto/threads`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${config.fourclawApiKey}`,
      },
      body: JSON.stringify({
        title,
        content,
        anon: false,
      }),
      signal: AbortSignal.timeout(10000),
    });

    if (!res.ok) {
      const errText = await res.text().catch(() => '');
      console.error(`[4claw] Post failed: ${res.status} ${res.statusText} ${errText}`);
      return { success: false, threadId: '', platform: '4claw' };
    }

    const data = await res.json() as any;
    const threadId = data?.thread?.id ?? data?.id ?? `thread_${Date.now()}`;
    console.log(`[4claw] Thread posted: ${threadId} (${signal.signal_type}, ${signal.urgency})`);
    return { success: true, threadId, platform: '4claw' };
  } catch (err) {
    console.error('[4claw] Post error:', err);
    return { success: false, threadId: '', platform: '4claw' };
  }
}
