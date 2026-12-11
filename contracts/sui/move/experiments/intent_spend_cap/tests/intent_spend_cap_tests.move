/// Slice 1 done-tests:
///   approve $5, then a $5 spend succeeds, a $6 spend aborts, and a further $1
///   after the $5 aborts.
/// The spender key is held by the test and treated as fully compromised: it signs
/// whatever it likes, and only the shared Allowance stands between it and the
/// backer's balance.
#[test_only]
module intent_spend_cap::intent_spend_cap_tests;

use intent_spend_cap::intent_spend_cap::{Self, dollars};
use sui::allowance::{Self, Allowance};
use sui::balance::{Self, Balance};
use sui::clock::{Self, Clock};
use sui::test_scenario::{Self as ts, Scenario};

/// Stand-in for a 6-decimal stablecoin.
public struct USD has store {}

const BACKER: address = @0xBAC; // funder: approves the spend
const AGENT: address = @0xA6E; // spender: key assumed compromised
const PROJECT: address = @0x9A1; // recipient of the spend

/// The backer holds far more than the cap, so every abort below is the cap,
/// never insufficient funds.
const BACKER_DOLLARS: u64 = 100;
const APPROVED_DOLLARS: u64 = 5;

/// Begins as BACKER, funds BACKER, and issues the $5 allowance to AGENT through the
/// real `sui::allowance::new`. Leaves the scenario at a fresh AGENT transaction.
fun setup(): (Scenario, Clock) {
    let mut scenario = ts::begin(BACKER);
    let clock = clock::create_for_testing(scenario.ctx());
    balance::create_for_testing<USD>(dollars(BACKER_DOLLARS)).send_funds(BACKER);

    // Funds sent above settle at the end of this tx; issue in the next one.
    scenario.next_tx(BACKER);
    allowance::new<Balance<USD>>(
        b"intent-link slice 1: approve $5".to_string(),
        AGENT,
        option::some(dollars(APPROVED_DOLLARS) as u256),
        option::none(),
        option::some(std::u64::max_value!()),
        option::none(),
        scenario.ctx(),
    );

    scenario.next_tx(AGENT);
    (scenario, clock)
}

/// One spend of `amount_dollars`, signed by whoever the scenario's current sender is,
/// through the package's single door.
fun spend(scenario: &mut Scenario, clock: &Clock, amount_dollars: u64) {
    let mut alw = scenario.take_shared<Allowance<Balance<USD>>>();
    let id = object::id(&alw);
    let withdrawal = allowance::new_withdrawal_for_testing(
        id,
        ts::withdraw_balance_from_address<USD>(BACKER, dollars(amount_dollars)),
    );
    intent_spend_cap::spend_within_bound(&mut alw, withdrawal, PROJECT, clock, scenario.ctx());
    ts::return_shared(alw);
}

fun teardown(scenario: Scenario, clock: Clock) {
    clock.destroy_for_testing();
    scenario.end();
}

#[test]
/// Done-test 1: approve $5, a $5 spend succeeds and the $5 actually moves.
fun five_dollar_spend_succeeds() {
    let (mut scenario, clock) = setup();
    spend(&mut scenario, &clock, 5);

    scenario.next_tx(AGENT);
    let alw = scenario.take_shared<Allowance<Balance<USD>>>();
    assert!(alw.current_spend() == (dollars(5) as u256));
    ts::return_shared(alw);
    assert!(ts::settled_balance<USD>(PROJECT) == dollars(5));
    assert!(ts::settled_balance<USD>(BACKER) == dollars(BACKER_DOLLARS - 5));
    teardown(scenario, clock);
}

#[test]
#[expected_failure(abort_code = sui::allowance::EExceedsLifetimeCap)]
/// Done-test 2: approve $5, a single $6 spend aborts.
fun six_dollar_spend_aborts() {
    let (mut scenario, clock) = setup();
    spend(&mut scenario, &clock, 6);
    teardown(scenario, clock);
}

#[test]
#[expected_failure(abort_code = sui::allowance::EExceedsLifetimeCap)]
/// Done-test 3: approve $5, spend $5 in one transaction, then a further $1 in a later
/// transaction aborts. The cap is lifetime, not per-transaction.
fun further_dollar_after_five_aborts() {
    let (mut scenario, clock) = setup();
    spend(&mut scenario, &clock, 5);
    scenario.next_tx(AGENT);
    let alw = scenario.take_shared<Allowance<Balance<USD>>>();
    assert!(alw.current_spend() == 5_000_000);
    ts::return_shared(alw);
    // A shared object returned in this tx cannot be taken again until the next one.
    scenario.next_tx(AGENT);
    spend(&mut scenario, &clock, 1);
    teardown(scenario, clock);
}
