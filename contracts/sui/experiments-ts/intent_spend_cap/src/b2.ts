/**
 * Intent Link slice 1, B2: "approve $5, spend at most $5" against a real LOCALNET.
 *
 * Done-tests, in 6-decimal base units on MIST:
 *   A  allowance cap 5_000_000: spend 5_000_000            -> succeeds, PROJECT receives 5_000_000
 *   B  same allowance, after A: spend 1_000_000            -> on-chain abort, sui::allowance EExceedsLifetimeCap
 *   C  fresh allowance cap 5_000_000: spend 6_000_000      -> on-chain abort, sui::allowance EExceedsLifetimeCap
 * Refusals are matched on the clever error (constantName, or #[error(code)] 3 / 16) plus
 * module `allowance`, never on the raw abortCode.
 *
 * B and C must abort ON CHAIN with a digest (a simulation-time refusal is not proof). So
 * they don't use the SDK allowance intent. Each is a hand-built PTB:
 *   input  FundsWithdrawal { MaxAmountU64(amount), Balance<SUI>, SenderAllowance(BACKER, allowance) }
 *          (`tx.withdrawal`, a plain input: sui::allowance has no public Move constructor for
 *          AllowanceWithdrawal; allowance.move:67 "Created via a PTB Argument")
 *   cmd0   0x2::allowance::balance_spend<SUI>(&mut Allowance, AllowanceWithdrawal, &Clock)
 *   cmd1   0x2::balance::send_funds<SUI>(result0, PROJECT)
 * with sender, gas price, gas budget and an AGENT-owned gas coin set explicitly, and the
 * allowance's initialSharedVersion taken from its creation effects. `tx.build()` is called
 * with NO client: if the SDK needed to resolve or simulate anything, it would throw, and
 * the run stops with GUARD. The signed bytes are submitted with `executeTransaction`.
 *
 * Safety properties (each enforced in code, not by convention):
 * - LOCALNET ONLY. The RPC and faucet are hardcoded to 127.0.0.1. There is no env
 *   override, and the script exits if SUI_ENV, SUI_LOCALNET_RPC or SUI_LOCALNET_FAUCET is set.
 * - NO PERSISTED KEYS. BACKER and AGENT are ed25519 keypairs generated in memory for
 *   this run. They are never written to disk or printed (only addresses are printed).
 *   It doesn't read any keystore. It doesn't use the harness `harness.ts` (which reads one).
 * - NO PUBLISH. It uses only framework entry points (0x2::allowance::new,
 *   0x2::allowance::balance_spend via the SDK's allowance intent, 0x2::coin::send_funds,
 *   0x2::balance::send_funds). The slice 1 Move package is never published.
 * - STOP RULE. If any over-cap spend SUCCEEDS, it prints STOP-THE-LINE and exits 3.
 *
 * Exit codes: 0 all done-tests hold · 2 allowances not enabled on this localnet (finding)
 *             3 STOP-THE-LINE (an over-cap spend went through) · 1 anything else.
 */

import { requestSuiFromFaucetV2 } from '@mysten/sui/faucet';
import { SuiGrpcClient } from '@mysten/sui/grpc';
import { Ed25519Keypair } from '@mysten/sui/keypairs/ed25519';
import { Transaction, type ObjectRef } from '@mysten/sui/transactions';

const RPC = 'http://127.0.0.1:9000';
const FAUCET = 'http://127.0.0.1:9123';
const SUI = '0x2::sui::SUI';
const BAL_SUI = `0x2::balance::Balance<${SUI}>`;

const CAP = 5_000_000n; // "$5" at 6-decimal scale
const BACKER_ADDRESS_BALANCE = 100_000_000n; // far above the cap, so refusals are the cap
const PROJECT = '0x' + '9a1'.padStart(64, '0'); // recipient; nobody holds its key

for (const v of ['SUI_ENV', 'SUI_LOCALNET_RPC', 'SUI_LOCALNET_FAUCET']) {
  if (process.env[v] !== undefined) {
    console.error(`refusing to run: ${v} is set; unset it (B2 is localnet-only)`);
    process.exit(1);
  }
}

const client = new SuiGrpcClient({ network: 'localnet', baseUrl: RPC });
const backer = Ed25519Keypair.generate();
const agent = Ed25519Keypair.generate();
const BACKER = backer.toSuiAddress();
const AGENT = agent.toSuiAddress();

type Created = { objectId: string; objectType: string; initialSharedVersion: string | null };
type SharedRef = { objectId: string; initialSharedVersion: string };
type Outcome =
  | { kind: 'success'; digest: string; created: Created[]; gasCoin: ObjectRef | null }
  | {
      kind: 'move-abort';
      digest: string;
      module?: string;
      constantName?: string;
      errorCode?: number;
      abortCode: string;
      raw: unknown;
    }
  | { kind: 'failed'; digest: string; raw: unknown }
  | { kind: 'rejected-before-execution'; message: string };

/** The gas coin's post-transaction ref from effects, or null if gas was not paid from a coin. */
function gasCoinFrom(g: { objectId: string; outputVersion: string | null; outputDigest: string | null } | null): ObjectRef | null {
  if (!g || !g.outputVersion || !g.outputDigest) return null;
  return { objectId: g.objectId, version: g.outputVersion, digest: g.outputDigest };
}

/** Builds AND executes inside one try, so a throw while building or resolving the
 *  transaction (e.g. the allowance intent) becomes an Outcome, never an escape. */
async function run(build: () => Transaction, signer: Ed25519Keypair): Promise<Outcome> {
  try {
    const result = await client.signAndExecuteTransaction({
      transaction: build(),
      signer,
      include: { effects: true, objectTypes: true },
    });
    const t = result.Transaction ?? result.FailedTransaction;
    if (result.Transaction && t.status.success) {
      await client.waitForTransaction({ digest: t.digest });
      const created = (t.effects?.changedObjects ?? [])
        .filter(c => c.idOperation === 'Created')
        .map(c => ({
          objectId: c.objectId,
          objectType: t.objectTypes?.[c.objectId] ?? '',
          initialSharedVersion: c.outputOwner?.$kind === 'Shared' ? c.outputOwner.Shared.initialSharedVersion : null,
        }));
      return { kind: 'success', digest: t.digest, created, gasCoin: gasCoinFrom(t.effects?.gasObject ?? null) };
    }
    const err = t.status.error;
    console.log(`  raw   ${t.digest} status.error = ${JSON.stringify(err)}`);
    if (err?.$kind === 'MoveAbort') {
      const abort = err.MoveAbort;
      return {
        kind: 'move-abort',
        digest: t.digest,
        module: abort.location?.module,
        constantName: abort.cleverError?.constantName,
        errorCode: abort.cleverError?.errorCode,
        abortCode: abort.abortCode,
        raw: err,
      };
    }
    return { kind: 'failed', digest: t.digest, raw: err };
  } catch (e) {
    const message = e instanceof Error ? e.message : String(e);
    console.log(`  raw   rejected before execution: ${message}`);
    return { kind: 'rejected-before-execution', message };
  }
}

/** True only for a clever-error abort from module `allowance` naming `constantName`
 *  (or carrying its #[error(code = ...)] `errorCode`). The raw abortCode is NOT used:
 *  clever errors encode line and constant into it. */
function isAllowanceAbort(o: Outcome, constantName: string, errorCode: number): boolean {
  return (
    o.kind === 'move-abort' &&
    o.module === 'allowance' &&
    (o.constantName === constantName || o.errorCode === errorCode)
  );
}

function must(o: Outcome, step: string): Extract<Outcome, { kind: 'success' }> {
  if (o.kind !== 'success') {
    console.error(`  FAIL  ${step}: ${JSON.stringify(o)}`);
    process.exit(1);
  }
  console.log(`  ok    ${step}  (${o.digest})`);
  return o;
}

async function addressBalance(owner: string): Promise<bigint> {
  const { balance } = await client.getBalance({ owner, coinType: SUI });
  return BigInt(balance.addressBalance);
}

const ALLOWANCE_TYPE_PREFIX =
  '0x0000000000000000000000000000000000000000000000000000000000000002::allowance::Allowance<';

async function newAllowance(name: string): Promise<SharedRef> {
  const o = await run(() => {
    const tx = new Transaction();
    tx.setSender(BACKER);
    tx.moveCall({
      target: '0x2::allowance::new',
      typeArguments: [BAL_SUI],
      arguments: [
        tx.pure.string(name),
        tx.pure.address(AGENT),
        tx.pure.option('u256', CAP),
        tx.pure.option('u64', null), // start: unset
        tx.pure.option('u64', 18_446_744_073_709_551_615n), // expiry: u64::MAX (untested dimension)
        // Option<RateLimit> is not a pure type; build `none` in the transaction.
        // If the runtime rejects this as an entry argument: STOP and report the error.
        tx.moveCall({ target: '0x1::option::none', typeArguments: ['0x2::allowance::RateLimit'] }),
      ],
    });
    return tx;
  }, backer);
  if (isAllowanceAbort(o, 'ENotEnabled', 16)) {
    console.log(`  FINDING  allowance::new aborted ENotEnabled: allowances are OFF on this localnet. ${JSON.stringify(o)}`);
    process.exit(2);
  }
  const ok = must(o, `issue allowance ${name} (cap ${CAP})`);
  const a = ok.created.find(c => c.objectType.startsWith(ALLOWANCE_TYPE_PREFIX));
  if (!a || !a.initialSharedVersion) {
    console.error(`  FAIL  no shared Allowance created in ${ok.digest}: ${JSON.stringify(ok.created)}`);
    process.exit(1);
  }
  console.log(`        allowance ${name} = ${a.objectId} (initialSharedVersion ${a.initialSharedVersion}, from creation effects)`);
  return { objectId: a.objectId, initialSharedVersion: a.initialSharedVersion };
}

/** Step A only: spend `amount` under the allowance via the SDK allowance intent (this
 *  path simulates during resolution, which is fine for a spend expected to succeed). */
function spendTx(allowanceId: string, amount: bigint): () => Transaction {
  return () => {
    const tx = new Transaction();
    tx.setSender(AGENT);
    const bal = tx.balance({ allowance: { objectId: allowanceId, funder: BACKER }, balance: amount, type: SUI });
    tx.moveCall({ target: '0x2::balance::send_funds', typeArguments: [SUI], arguments: [bal, tx.pure.address(PROJECT)] });
    return tx;
  };
}

const GAS_BUDGET = 50_000_000n;
const CLOCK: SharedRef = { objectId: '0x6', initialSharedVersion: '1' };

/** B / C: an over-cap spend that must abort ON CHAIN. Returns AGENT's gas coin after the tx. */
async function overCapSpendOnChain(
  step: string,
  allowance: SharedRef,
  amount: bigint,
  gasCoin: ObjectRef,
  gasPrice: bigint,
): Promise<ObjectRef> {
  const projectBefore = await addressBalance(PROJECT);
  const backerBefore = await addressBalance(BACKER);

  const tx = new Transaction();
  tx.setSender(AGENT);
  tx.setGasOwner(AGENT);
  tx.setGasPrice(gasPrice);
  tx.setGasBudget(GAS_BUDGET);
  tx.setGasPayment([gasCoin]);
  const alw = tx.sharedObjectRef({ ...allowance, mutable: true });
  const clock = tx.sharedObjectRef({ ...CLOCK, mutable: false });
  const withdrawal = tx.withdrawal({ from: 'allowance', allowance: allowance.objectId, funder: BACKER, amount, type: SUI });
  const [bal] = tx.moveCall({ target: '0x2::allowance::balance_spend', typeArguments: [SUI], arguments: [alw, withdrawal, clock] });
  tx.moveCall({ target: '0x2::balance::send_funds', typeArguments: [SUI], arguments: [bal, tx.pure.address(PROJECT)] });

  // GUARD: build with NO client. Any resolution (object lookup, gas selection, dryRun /
  // simulate for budget) needs a client and throws here instead of touching the network.
  let bytes: Uint8Array;
  try {
    bytes = await tx.build();
  } catch (e) {
    const message = e instanceof Error ? e.message : String(e);
    console.error(`  GUARD ${step}: tx.build() wanted the network (would resolve/simulate): ${message}`);
    process.exit(1);
  }
  const built = Transaction.from(bytes).getData();
  const pay = built.gasData.payment ?? [];
  if (
    String(built.gasData.budget) !== String(GAS_BUDGET) ||
    String(built.gasData.price) !== String(gasPrice) ||
    pay.length !== 1 || pay[0].objectId !== gasCoin.objectId
  ) {
    console.error(`  GUARD ${step}: built gasData differs from what was set: ${JSON.stringify(built.gasData)}`);
    process.exit(1);
  }
  console.log(`  built ${step}: offline, gas price ${gasPrice}, budget ${GAS_BUDGET}, coin ${gasCoin.objectId}@${gasCoin.version}`);

  const { signature } = await agent.signTransaction(bytes);
  let result;
  try {
    result = await client.executeTransaction({
      transaction: bytes,
      signatures: [signature],
      include: { effects: true, balanceChanges: true },
    });
  } catch (e) {
    const message = e instanceof Error ? e.message : String(e);
    console.error(`  FAIL  ${step}: rejected by the validator before execution (no digest): ${message}`);
    process.exit(1);
  }
  const t = result.Transaction ?? result.FailedTransaction;
  await client.waitForTransaction({ digest: t.digest });
  console.log(`  raw   ${step} ${t.digest} status = ${JSON.stringify(t.status)}`);
  console.log(`  raw   ${step} gasUsed = ${JSON.stringify(t.effects?.gasUsed)} balanceChanges = ${JSON.stringify(t.balanceChanges)}`);

  if (t.status.success) {
    console.error(`  STOP-THE-LINE  ${step}: over-cap spend SUCCEEDED on chain (${t.digest})`);
    process.exit(3);
  }
  const err = t.status.error;
  const abort = err.$kind === 'MoveAbort' ? err.MoveAbort : undefined;
  const inConsume = abort?.location?.functionName
    ? abort.location.functionName === 'consume'
    : /::allowance::consume/.test(err.message);
  const isCap =
    !!abort &&
    abort.location?.module === 'allowance' &&
    inConsume &&
    (abort.cleverError?.constantName === 'EExceedsLifetimeCap' || abort.cleverError?.errorCode === 3);

  const g = t.effects?.gasUsed;
  const gasCharged = g ? BigInt(g.computationCost) + BigInt(g.storageCost) - BigInt(g.storageRebate) : 0n;
  const gasOwner = t.effects?.gasObject?.outputOwner;
  const gasFromAgent = gasOwner?.$kind === 'AddressOwner' && gasOwner.AddressOwner === AGENT;
  const agentDelta = (t.balanceChanges ?? []).filter(b => b.address === AGENT).reduce((n, b) => n + BigInt(b.amount), 0n);
  const touchedOthers = (t.balanceChanges ?? []).filter(b => b.address === PROJECT || b.address === BACKER);

  const projectAfter = await addressBalance(PROJECT);
  const backerAfter = await addressBalance(BACKER);

  const checks: [string, boolean][] = [
    [`MoveAbort in 0x2::allowance::consume, EExceedsLifetimeCap (module=${abort?.location?.module}, fn=${abort?.location?.functionName ?? 'n/a'}, constant=${abort?.cleverError?.constantName}, errorCode=${abort?.cleverError?.errorCode})`, isCap],
    [`on-chain digest ${t.digest}`, t.digest.length > 0],
    [`gas charged ${gasCharged} > 0 from AGENT's coin`, gasCharged > 0n && gasFromAgent],
    [`AGENT balance change ${agentDelta} < 0`, agentDelta < 0n],
    [`PROJECT unchanged ${projectBefore} -> ${projectAfter}`, projectAfter === projectBefore],
    [`BACKER unchanged ${backerBefore} -> ${backerAfter}`, backerAfter === backerBefore],
    [`no balance change for PROJECT/BACKER in effects`, touchedOthers.length === 0],
  ];
  let ok = true;
  for (const [label, pass] of checks) {
    console.log(`  ${pass ? 'PASS ' : 'FAIL '} ${step}: ${label}`);
    ok &&= pass;
  }
  if (projectAfter !== projectBefore) {
    console.error(`  STOP-THE-LINE  ${step}: PROJECT balance moved on a failed over-cap spend`);
    process.exit(3);
  }
  if (!ok) process.exit(1);

  const next = gasCoinFrom(t.effects?.gasObject ?? null);
  if (!next) {
    console.error(`  FAIL  ${step}: no gas coin in effects to chain into the next step`);
    process.exit(1);
  }
  return next;
}

async function main(): Promise<void> {
  // ---- 0. Preflight: prove we are on a local chain and read the feature flag. ----
  const { chainIdentifier } = await client.getChainIdentifier();
  // getProtocolConfig may not be served by localnet; if not, allowance::new's ENotEnabled answers it.
  const protocolConfig = await client
    .getProtocolConfig()
    .then(r => r.protocolConfig)
    .catch((e: Error) => {
      console.log(`  note  getProtocolConfig unavailable: ${e.message}`);
      return undefined;
    });
  const flag = protocolConfig?.featureFlags['enable_allowances'];
  console.log(`\nIntent Link slice 1 B2 — localnet ${RPC}, chain ${chainIdentifier}, protocol ${protocolConfig?.protocolVersion ?? 'unknown'}`);
  console.log(`  enable_allowances = ${flag === undefined ? 'not reported' : flag}`);
  // Reference gas price, read once BEFORE any build (B/C builds are offline).
  const gasPrice = BigInt((await client.getReferenceGasPrice()).referenceGasPrice);
  console.log(`  reference gas price = ${gasPrice}`);
  console.log(`  BACKER ${BACKER}\n  AGENT  ${AGENT}\n  PROJECT ${PROJECT}\n`);
  if (flag === false) {
    console.log('  FINDING  allowances are OFF on this localnet; stopping before any transaction.');
    process.exit(2);
  }

  // ---- 1. Fund from the LOCAL faucet only; move BACKER funds into its address balance. ----
  await requestSuiFromFaucetV2({ host: FAUCET, recipient: BACKER });
  await requestSuiFromFaucetV2({ host: FAUCET, recipient: AGENT });
  for (let i = 0; i < 30; i++) {
    const [b, a] = await Promise.all([client.getBalance({ owner: BACKER }), client.getBalance({ owner: AGENT })]);
    if (BigInt(b.balance.coinBalance) > 0n && BigInt(a.balance.coinBalance) > 0n) break;
    await new Promise(r => setTimeout(r, 1000));
  }
  must(
    await run(() => {
      const tx = new Transaction();
      tx.setSender(BACKER);
      const [c] = tx.splitCoins(tx.gas, [BACKER_ADDRESS_BALANCE]);
      tx.moveCall({ target: '0x2::coin::send_funds', typeArguments: [SUI], arguments: [c, tx.pure.address(BACKER)] });
      return tx;
    }, backer),
    `BACKER address balance += ${BACKER_ADDRESS_BALANCE}`,
  );
  console.log(`  BACKER address balance = ${await addressBalance(BACKER)}`);

  // ---- 2. A: approve 5_000_000, spend 5_000_000 -> succeeds and the funds arrive. ----
  const allowanceA = await newAllowance('intent-link slice1 A');
  const spendA = must(await run(spendTx(allowanceA.objectId, CAP), agent), `A  spend ${CAP} under cap ${CAP}`);
  const projectAfterA = await addressBalance(PROJECT);
  console.log(`  ${projectAfterA === CAP ? 'PASS ' : 'FAIL '} A  PROJECT address balance = ${projectAfterA} (expect ${CAP})`);
  if (projectAfterA !== CAP) process.exit(1);

  // AGENT's gas coin for B comes from A's effects.
  if (!spendA.gasCoin) {
    console.error(`  FAIL  A's effects carry no AGENT gas coin to reuse (${spendA.digest}); not looking one up`);
    process.exit(1);
  }

  // ---- 3. B: a further 1_000_000 on allowance A -> on-chain abort with a digest. ----
  const coinAfterB = await overCapSpendOnChain('B  spend 1_000_000 after 5_000_000', allowanceA, 1_000_000n, spendA.gasCoin, gasPrice);

  // ---- 4. C: fresh allowance (cap 5_000_000), single 6_000_000 -> on-chain abort with a digest. ----
  const allowanceC = await newAllowance('intent-link slice1 C');
  await overCapSpendOnChain('C  spend 6_000_000 under cap 5_000_000', allowanceC, 6_000_000n, coinAfterB, gasPrice);

  const projectEnd = await addressBalance(PROJECT);
  console.log(`  ${projectEnd === CAP ? 'PASS ' : 'FAIL '} end  PROJECT address balance = ${projectEnd} (expect ${CAP}: nothing over-cap moved)`);
  if (projectEnd !== CAP) process.exit(3);
  console.log('\nB2: all three done-tests hold on localnet.\n');
}

main().catch((e: unknown) => {
  console.error(`  FAIL  unhandled: ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
  process.exit(1);
});
