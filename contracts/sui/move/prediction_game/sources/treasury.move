/// Treasury Module for Prediction Game
///
/// Handles atomic settlement: consumes OracleResult hot potato,
/// updates fixture, and distributes payouts to winners.
///
/// Settlement PTB (2 commands, atomic):
///   Command 0: oracle::post_result() -> OracleResult (hot potato)
///   Command 1: treasury::settle(fixture, oracle_result, predictions)
///
/// Payout math: winner_payout = (user_stake / winning_pool) * total_pool
module prediction_game::treasury {
    use std::option::{Self, Option};
    use sui::event;

    use prediction_game::fixture::{Self, Fixture};
    use prediction_game::prediction::{Self, Prediction};
    use prediction_game::oracle::{Self, OracleResult};
    use prediction_game::admin::AdminCap;

    // ==================== Error Codes ====================
    const E_FIXTURE_MISMATCH: u64 = 500;
    const E_ALREADY_SETTLED: u64 = 502;

    // ==================== Events ====================

    public struct FixtureSettled has copy, drop {
        fixture_id: ID,
        result: u8,
        total_pool: u64,
        winning_pool: u64,
        winner_count: u64,
        timestamp: u64,
    }

    // ==================== Public Functions ====================

    /// Settle a fixture atomically. Consumes the OracleResult hot potato.
    public fun settle(
        fixture: &mut Fixture,
        oracle_result: OracleResult,
        predictions: &mut vector<Prediction>,
        ctx: &mut TxContext,
    ) {
        // Consume hot potato
        let (fixture_id, result, timestamp) = oracle::consume(oracle_result);

        // Verify fixture matches
        assert!(fixture_id == fixture::get_id(fixture), E_FIXTURE_MISMATCH);
        assert!(fixture::get_status(fixture) != fixture::status_settled(), E_ALREADY_SETTLED);

        let total_pool = fixture::get_total_pool_value(fixture);
        let winning_pool = fixture::get_pool_value_for_outcome(fixture, result);

        // Update fixture status
        fixture::set_result(fixture, result);

        // Calculate and distribute payouts
        let len = predictions.length();
        let mut i: u64 = 0;
        let mut winner_count: u64 = 0;
        let mut last_winner_idx: Option<u64> = option::none();

        while (i < len) {
            let pred = &mut predictions[i];

            if (prediction::get_outcome(pred) == result) {
                last_winner_idx = option::some(i);
                winner_count = winner_count + 1;
            };

            i = i + 1;
        };

        // Second pass: calculate and distribute payouts
        let mut i: u64 = 0;
        let mut total_distributed: u64 = 0;

        while (i < len) {
            let pred = &mut predictions[i];

            if (prediction::get_outcome(pred) == result) {
                // Winner: proportional payout
                let stake = prediction::get_stake_amount(pred);
                let payout_amount = if (winning_pool > 0) {
                    (((stake as u128) * (total_pool as u128) / (winning_pool as u128)) as u64)
                } else {
                    0
                };

                // Last winner gets any remaining dust due to rounding
                let final_payout = if (option::is_some(&last_winner_idx) && option::borrow(&last_winner_idx) == &i) {
                    let remaining = total_pool - total_distributed;
                    remaining
                } else {
                    payout_amount
                };

                prediction::set_won(pred, final_payout);
                total_distributed = total_distributed + final_payout;

                if (final_payout > 0) {
                    let payout_coin = fixture::withdraw_pool(fixture, final_payout, ctx);
                    prediction::deposit_payout(pred, payout_coin);
                };
            } else {
                prediction::set_lost(pred);
            };

            i = i + 1;
        };

        event::emit(FixtureSettled {
            fixture_id,
            result,
            total_pool,
            winning_pool,
            winner_count,
            timestamp,
        });
    }

    /// Emergency settlement by admin (bypasses oracle).
    public fun emergency_settle(
        _admin: &AdminCap,
        fixture: &mut Fixture,
        result: u8,
        predictions: &mut vector<Prediction>,
        ctx: &mut TxContext,
    ) {
        assert!(fixture::get_status(fixture) != fixture::status_settled(), E_ALREADY_SETTLED);

        let total_pool = fixture::get_total_pool_value(fixture);
        let winning_pool = fixture::get_pool_value_for_outcome(fixture, result);

        fixture::set_result(fixture, result);

        let len = predictions.length();
        let mut i: u64 = 0;
        let mut last_winner_idx: Option<u64> = option::none();

        // First pass: find last winner
        while (i < len) {
            let pred = &mut predictions[i];

            if (prediction::get_outcome(pred) == result) {
                last_winner_idx = option::some(i);
            };

            i = i + 1;
        };

        // Second pass: calculate and distribute payouts
        let mut i: u64 = 0;
        let mut total_distributed: u64 = 0;

        while (i < len) {
            let pred = &mut predictions[i];

            if (prediction::get_outcome(pred) == result) {
                let stake = prediction::get_stake_amount(pred);
                let payout_amount = if (winning_pool > 0) {
                    (((stake as u128) * (total_pool as u128) / (winning_pool as u128)) as u64)
                } else {
                    0
                };

                // Last winner gets any remaining dust due to rounding
                let final_payout = if (option::is_some(&last_winner_idx) && option::borrow(&last_winner_idx) == &i) {
                    let remaining = total_pool - total_distributed;
                    remaining
                } else {
                    payout_amount
                };

                prediction::set_won(pred, final_payout);
                total_distributed = total_distributed + final_payout;

                if (final_payout > 0) {
                    let payout_coin = fixture::withdraw_pool(fixture, final_payout, ctx);
                    prediction::deposit_payout(pred, payout_coin);
                };
            } else {
                prediction::set_lost(pred);
            };

            i = i + 1;
        };
    }
}
