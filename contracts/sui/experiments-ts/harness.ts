/**
 * Harness bindings for experiment spikes. Copied into each experiment by
 * `nx run sui:new-experiment` so spikes stay self-contained.
 *
 * - Signs with the harness key in contracts/sui/.sui/client (never ~/.sui).
 * - Talks gRPC: public fullnodes no longer serve JSON-RPC.
 * - Reads package IDs from contracts/sui/deployments/<env>/<package>.json.
 *
 * SUI_ENV selects local (default), devnet, testnet or mainnet.
 */

import { SuiGrpcClient } from '@mysten/sui/grpc';
import { Ed25519Keypair } from '@mysten/sui/keypairs/ed25519';
import type { Transaction } from '@mysten/sui/transactions';
import { existsSync, readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const SUI_ROOT = findSuiRoot(dirname(fileURLToPath(import.meta.url)));

const RPC: Record<string, string> = {
  local: process.env.SUI_LOCALNET_RPC ?? 'http://127.0.0.1:9000',
  devnet: 'https://fullnode.devnet.sui.io:443',
  testnet: 'https://fullnode.testnet.sui.io:443',
  mainnet: 'https://fullnode.mainnet.sui.io:443',
};

export interface Deployment {
  package: string;
  env: string;
  chainId: string;
  packageId: string;
  upgradeCap: string | null;
  created: { objectId: string; objectType: string }[];
  digest: string;
}

export interface CreatedObject {
  objectId: string;
  objectType: string;
}

export function harness(env = process.env.SUI_ENV ?? 'local') {
  const baseUrl = RPC[env];
  if (!baseUrl)
    throw new Error(
      `unknown SUI_ENV ${env}; expected ${Object.keys(RPC).join(', ')}`,
    );

  const client = new SuiGrpcClient({
    network: env === 'local' ? 'localnet' : env,
    baseUrl,
  });
  const signer = loadActiveKeypair();
  const address = signer.toSuiAddress();

  function deployment(name: string): Deployment {
    const file = resolve(SUI_ROOT, 'deployments', env, `${name}.json`);
    if (!existsSync(file)) {
      throw new Error(
        `no ${env} deployment for ${name}; run: pnpm nx run sui:publish --args=move/experiments/${name}`,
      );
    }
    return JSON.parse(readFileSync(file, 'utf8')) as Deployment;
  }

  /** Signs, executes and waits; throws on failure; returns created objects. */
  async function execute(transaction: Transaction): Promise<CreatedObject[]> {
    const result = await client.signAndExecuteTransaction({
      transaction,
      signer,
      include: { effects: true, objectTypes: true },
    });
    const tx = result.Transaction ?? result.FailedTransaction;
    if (!result.Transaction || !tx.status.success) {
      throw new Error(
        `transaction ${tx.digest} failed: ${JSON.stringify(tx.status.error)}`,
      );
    }
    await client.waitForTransaction({ digest: tx.digest });
    return tx.effects.changedObjects
      .filter(change => change.idOperation === 'Created')
      .map(change => ({
        objectId: change.objectId,
        objectType: tx.objectTypes[change.objectId] ?? '',
      }));
  }

  return { env, client, signer, address, deployment, execute };
}

function loadActiveKeypair(): Ed25519Keypair {
  const clientDir = resolve(
    SUI_ROOT,
    process.env.SUI_HARNESS_STATE_DIR ?? '.sui',
    'client',
  );
  const configPath = resolve(clientDir, 'client.yaml');
  if (!existsSync(configPath)) {
    throw new Error(
      'no harness client config; run: pnpm nx run sui:bootstrap',
    );
  }
  const config = readFileSync(configPath, 'utf8');
  const keystorePath =
    config.match(/^\s+File:\s*(.+)$/m)?.[1]?.trim() ??
    resolve(clientDir, 'sui.keystore');
  const active = config.match(/^active_address:\s*"?(0x[0-9a-f]+)"?/m)?.[1];

  const keys = JSON.parse(readFileSync(keystorePath, 'utf8')) as string[];
  for (const encoded of keys) {
    const bytes = Buffer.from(encoded, 'base64');
    if (bytes[0] !== 0) continue; // 0 = ed25519 flag; the harness only generates ed25519
    const keypair = Ed25519Keypair.fromSecretKey(bytes.subarray(1));
    if (!active || keypair.toSuiAddress() === active) return keypair;
  }
  throw new Error(
    `active address ${active} has no ed25519 key in ${keystorePath}`,
  );
}

function findSuiRoot(from: string): string {
  let dir = from;
  while (!existsSync(resolve(dir, 'toolchain.env'))) {
    const parent = dirname(dir);
    if (parent === dir)
      throw new Error(
        'contracts/sui/toolchain.env not found above this script',
      );
    dir = parent;
  }
  return dir;
}
