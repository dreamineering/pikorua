/// Intent Link slice 1: "approve $5, spend at most $5", enforced by `sui::allowance`.
///
/// This package deliberately adds almost nothing. The bound lives in the framework's
/// shared `Allowance` object, not here (a wrapper that could hide the primitive's own
/// refusals was considered and rejected). Issuance is NOT a door of this
/// package: `sui::allowance::new` is `entry`-only by design, so a backer approves a
/// spend by calling it directly in their own transaction.
///
/// The one thing this package owns is the single value-moving door, `spend_within_bound`,
/// which charges the allowance and delivers the funds to a recipient in the same call,
/// so a charged limit and a payment can never come apart.
module intent_spend_cap::intent_spend_cap;

use sui::allowance::{Allowance, AllowanceWithdrawal};
use sui::balance::Balance;
use sui::clock::Clock;

/// Base units per display dollar. Mirrors a 6-decimal stablecoin (USDC on Sui), so
/// "$5" is 5_000_000 units. On localnet the same scale is applied to MIST.
const UNITS_PER_DOLLAR: u64 = 1_000_000;

/// Converts whole display dollars to base units.
public fun dollars(amount: u64): u64 { amount * UNITS_PER_DOLLAR }

/// The sole value-moving door. Charges `allowance` for the withdrawal and sends the
/// funds to `recipient`.
///
/// Every refusal is the framework's own named abort from `sui::allowance`:
/// ENotSpender | EWrongAllowance | EWrongFunder | ENotStarted | EExpired
/// | EExceedsLifetimeCap | EExceedsRateLimit | EHasApp | ESponsorWithdrawalNotEnabled.
/// This module adds no checks of its own, so it cannot weaken any of them.
public fun spend_within_bound<C>(
    allowance: &mut Allowance<Balance<C>>,
    withdrawal: AllowanceWithdrawal<Balance<C>>,
    recipient: address,
    clock: &Clock,
    ctx: &TxContext,
) {
    allowance.balance_spend(withdrawal, clock, ctx).send_funds(recipient);
}
