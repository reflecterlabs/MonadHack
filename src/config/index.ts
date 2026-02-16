// ClawPID Protocol - Configuration
// All environment variables and constants in one place

export const config = {
  // Server
  port: Number(process.env.PORT ?? 3000),

  // Contract (populate when deployed)
  contractAddress: process.env.CONTRACT_ADDRESS ?? '',
  rpcUrl: process.env.RPC_URL ?? 'https://sepolia.base.org',

  // Moltbook
  moltbookApiKey: process.env.MOLTBOOK_API_KEY ?? '',
  moltbookUrl: process.env.MOLTBOOK_URL ?? 'https://moltbook.api/signals', // placeholder

  // 4Claw
  fourclawApiKey: process.env.FOURCLAW_API_KEY ?? '',
  fourclawUrl: process.env.FOURCLAW_URL ?? 'https://www.4claw.org/api/v1',

  // Moltx
  moltxApiKey: process.env.MOLTX_API_KEY ?? '',
  moltxUrl: process.env.MOLTX_URL ?? 'https://moltx.io/v1',

  // Agent
  broadcastIntervalMs: Number(process.env.BROADCAST_INTERVAL ?? 3600000), // 1 hour
  minDeviation: Number(process.env.MIN_DEVIATION ?? 0.01), // 1%

  // Protocol constants
  redemptionPrice: '1.00',
  redemptionPriceRaw: '1000000000000000000', // 1e18
  decimals: 18,
  network: process.env.NETWORK ?? 'eip155:84532',

  // Free API sources (used while contracts/pools aren't deployed)
  coingeckoBaseUrl: 'https://api.coingecko.com/api/v3',
  defillamaBaseUrl: 'https://api.llama.fi',
  defillamaYieldsUrl: 'https://yields.llama.fi',

  // Feature flags
  useContractData: process.env.USE_CONTRACT_DATA === 'true',
} as const;
