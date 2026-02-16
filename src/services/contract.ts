// ClawPID Protocol - Contract Service
// Reads on-chain state from the deployed PIDStablecoin contract

import { config } from '../config/index.js';
import { ethers } from 'ethers';

// Contract ABI matching the deployed PIDStablecoin.sol
const PID_ABI = [
  'function getMarketPrice() external view returns (uint256)',
  'function getTWAP() external view returns (uint256)',
  'function getCurrentRate() external view returns (uint256)',
  'function targetPrice() external view returns (uint256)',
  'function KP() external view returns (uint256)',
  'function getProtocolStats() external view returns (uint256,uint256,uint256,uint256,uint256,uint256)',
];

// Initialize provider and contract (only if configured)
let provider: ethers.JsonRpcProvider | null = null;
let contract: ethers.Contract | null = null;

if (config.contractAddress && config.rpcUrl) {
  try {
    provider = new ethers.JsonRpcProvider(config.rpcUrl);
    contract = new ethers.Contract(config.contractAddress, PID_ABI, provider);
    console.log('[contract] Connected to PIDStablecoin at', config.contractAddress);
  } catch (err) {
    console.error('[contract] Failed to initialize:', err);
  }
}

/**
 * Reads market price from the on-chain PIDStablecoin contract.
 */
export async function getContractMarketPrice(): Promise<bigint | null> {
  if (!config.useContractData || !contract) {
    return null;
  }

  try {
    const price: bigint = await contract.getMarketPrice();
    return price;
  } catch (err) {
    console.error('[contract] Failed to read getMarketPrice:', err);
    return null;
  }
}

/**
 * Reads TWAP price from the on-chain PIDStablecoin contract.
 */
export async function getContractTwapPrice(): Promise<bigint | null> {
  if (!config.useContractData || !contract) {
    return null;
  }

  try {
    const price: bigint = await contract.getTWAP();
    return price;
  } catch (err) {
    console.error('[contract] Failed to read getTWAP:', err);
    return null;
  }
}

/**
 * Reads current interest rate from the on-chain PIDStablecoin contract.
 */
export async function getContractCurrentRate(): Promise<bigint | null> {
  if (!config.useContractData || !contract) {
    return null;
  }

  try {
    const rate: bigint = await contract.getCurrentRate();
    return rate;
  } catch (err) {
    console.error('[contract] Failed to read getCurrentRate:', err);
    return null;
  }
}
