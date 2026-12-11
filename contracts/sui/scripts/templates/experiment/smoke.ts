/**
 * Localnet smoke run for __NAME__: shares a counter, increments it, reads it back.
 *
 * Prerequisites: localnet-up, fund, publish --args=move/experiments/__NAME__
 * Run: pnpm smoke            (SUI_ENV=testnet to target a real publish)
 */

import { Transaction } from '@mysten/sui/transactions';
import { harness } from './harness.ts';

const h = harness();
const deployment = h.deployment('__NAME__');
const target = (fn: string) => `${deployment.packageId}::__NAME__::${fn}`;

console.log(`\n__NAME__ on ${h.env} (${h.address})\n`);

const create = new Transaction();
create.moveCall({ target: target('create_shared') });
const created = await h.execute(create);
const counterId = created.find(c =>
  c.objectType.endsWith('::__NAME__::Counter'),
)?.objectId;
if (!counterId) throw new Error('no Counter created');
console.log(`  PASS  shared counter ${counterId}`);

const bump = new Transaction();
bump.moveCall({
  target: target('increment'),
  arguments: [bump.object(counterId)],
});
await h.execute(bump);

const { object } = await h.client.getObject({
  objectId: counterId,
  include: { json: true },
});
const value = Number((object.json as { value?: string } | null)?.value);
if (value !== 1) throw new Error(`expected value 1, got ${value}`);
console.log('  PASS  increment visible on chain\n');
