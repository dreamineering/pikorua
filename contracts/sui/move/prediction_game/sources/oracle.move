/// Oracle Module for Prediction Game
///
/// Implements the hot potato pattern for atomic settlement.
/// OracleResult has NO abilities — it MUST be consumed by treasury::settle()
/// in the same PTB. If not consumed, the transaction fails.
///
/// Flow: oracle agent calls post_result() → returns OracleResult →
///       treasury::settle() consumes it → fixture settled atomically.
module prediction_game::oracle {
    use sui::object::{Self, ID};
    use sui::clock::{Self, Clock};
    use sui::tx_context::TxContext;
    use sui::event;

    use prediction_game::admin::OracleCap;
    use prediction_game::fixture::{Self, Fixture};

    // ==================== Error Codes ====================
    const E_TOO_EARLY: u64 = 400;
    const E_ALREADY_SETTLED: u64 = 401;
    const E_INVALID_RESULT: u64 = 402;

    // ==================== Data Structures ====================

    /// HOT POTATO: no abilities (no key, store, copy, drop).
    /// Must be consumed in the same PTB that creates it.
    /// This enforces atomic settlement — oracle result and payout
    /// distribution happen in a single transaction or not at all.
    public struct OracleResult {
        fixture_id: ID,
        result: u8,
        timestamp: u64,
    }

    // ==================== Events ====================

    public struct ResultPosted has copy, drop {
        fixture_id: ID,
        result: u8,
        timestamp: u64,
    }

    // ==================== Public Functions ====================

    /// Oracle agent posts a match result. Returns a hot potato OracleResult
    /// that MUST be consumed by treasury::settle() in the same PTB.
    public fun post_result(
        _cap: &OracleCap,
        fixture: &Fixture,
        result: u8,
        clock: &Clock,
        _ctx: &mut TxContext,
    ): OracleResult {
        let now = clock::timestamp_ms(clock);

        // Guard: match must be past kickoff
        assert!(now >= fixture::get_kickoff_epoch_ms(fixture), E_TOO_EARLY);
        // Guard: match not already settled
        assert!(fixture::get_status(fixture) != fixture::status_settled(), E_ALREADY_SETTLED);
        // Guard: valid outcome
        assert!(result <= fixture::outcome_away(), E_INVALID_RESULT);

        event::emit(ResultPosted {
            fixture_id: fixture::get_id(fixture),
            result,
            timestamp: now,
        });

        OracleResult {
            fixture_id: fixture::get_id(fixture),
            result,
            timestamp: now,
        }
    }

    // ==================== Accessors (for treasury to read before consuming) ====================

    public fun get_fixture_id(oracle_result: &OracleResult): ID {
        oracle_result.fixture_id
    }

    public fun get_result(oracle_result: &OracleResult): u8 {
        oracle_result.result
    }

    public fun get_timestamp(oracle_result: &OracleResult): u64 {
        oracle_result.timestamp
    }

    /// Consume the hot potato. Called by treasury::settle().
    /// Destructures the OracleResult — this is the only way to "use it up".
    public fun consume(oracle_result: OracleResult): (ID, u8, u64) {
        let OracleResult { fixture_id, result, timestamp } = oracle_result;
        (fixture_id, result, timestamp)
    }
}
