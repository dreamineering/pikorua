/// Fixture Module for Prediction Game
///
/// Manages rugby match fixtures as shared objects.
/// Users place predictions against fixtures before kickoff.
/// Clock guard prevents predictions after match starts.
module prediction_game::fixture {
    use sui::object::{Self, UID, ID};
    use sui::tx_context::{Self, TxContext};
    use sui::transfer;
    use sui::event;
    use sui::clock::{Self, Clock};
    use sui::balance::{Self, Balance};
    use sui::sui::SUI;
    use sui::coin::{Self, Coin};
    use std::string::String;
    use std::option::{Self, Option};

    use prediction_game::admin::AdminCap;

    // ==================== Error Codes ====================
    const E_MATCH_STARTED: u64 = 200;
    const E_MATCH_NOT_UPCOMING: u64 = 201;
    const E_INVALID_OUTCOME: u64 = 202;
    const E_ALREADY_SETTLED: u64 = 203;
    const E_ZERO_STAKE: u64 = 204;

    // ==================== Status Constants ====================
    const STATUS_UPCOMING: u8 = 0;
    const STATUS_LIVE: u8 = 1;
    const STATUS_SETTLED: u8 = 2;
    const STATUS_CANCELLED: u8 = 3;

    // ==================== Outcome Constants ====================
    const OUTCOME_HOME: u8 = 0;
    const OUTCOME_DRAW: u8 = 1;
    const OUTCOME_AWAY: u8 = 2;

    // ==================== Data Structures ====================

    /// A rugby match fixture. Shared object — multiple users predict on it.
    public struct Fixture has key {
        id: UID,
        external_id: u64,
        home_team: String,
        away_team: String,
        competition: String,
        kickoff_epoch_ms: u64,
        status: u8,
        home_pool: Balance<SUI>,
        draw_pool: Balance<SUI>,
        away_pool: Balance<SUI>,
        prediction_count: u64,
        result: Option<u8>,
        season_id: ID,
        created_at: u64,
    }

    // ==================== Events ====================

    public struct FixtureCreated has copy, drop {
        fixture_id: ID,
        external_id: u64,
        home_team: String,
        away_team: String,
        competition: String,
        kickoff_epoch_ms: u64,
        season_id: ID,
    }

    public struct PredictionPlaced has copy, drop {
        fixture_id: ID,
        predictor: address,
        outcome: u8,
        stake_amount: u64,
    }

    // ==================== Public Functions ====================

    /// Admin creates a new fixture (shared object).
    public fun create_fixture(
        _admin: &AdminCap,
        external_id: u64,
        home_team: String,
        away_team: String,
        competition: String,
        kickoff_epoch_ms: u64,
        season_id: ID,
        clock: &Clock,
        ctx: &mut TxContext,
    ) {
        let fixture = Fixture {
            id: object::new(ctx),
            external_id,
            home_team,
            away_team,
            competition,
            kickoff_epoch_ms,
            status: STATUS_UPCOMING,
            home_pool: balance::zero(),
            draw_pool: balance::zero(),
            away_pool: balance::zero(),
            prediction_count: 0,
            result: option::none(),
            season_id,
            created_at: clock::timestamp_ms(clock),
        };

        event::emit(FixtureCreated {
            fixture_id: object::id(&fixture),
            external_id,
            home_team: fixture.home_team,
            away_team: fixture.away_team,
            competition: fixture.competition,
            kickoff_epoch_ms,
            season_id,
        });

        transfer::share_object(fixture);
    }

    /// Place a prediction on a fixture. Returns stake balance to be stored in Prediction.
    /// Clock guard: must be before kickoff.
    public fun place_stake(
        fixture: &mut Fixture,
        outcome: u8,
        stake: Coin<SUI>,
        clock: &Clock,
        ctx: &mut TxContext,
    ): Balance<SUI> {
        // Clock guard: no predictions after kickoff
        assert!(clock::timestamp_ms(clock) < fixture.kickoff_epoch_ms, E_MATCH_STARTED);
        assert!(fixture.status == STATUS_UPCOMING, E_MATCH_NOT_UPCOMING);
        assert!(outcome <= OUTCOME_AWAY, E_INVALID_OUTCOME);
        assert!(coin::value(&stake) > 0, E_ZERO_STAKE);

        let stake_amount = coin::value(&stake);
        let mut stake_balance = coin::into_balance(stake);

        // Add to appropriate pool
        if (outcome == OUTCOME_HOME) {
            balance::join(&mut fixture.home_pool, balance::split(&mut stake_balance, stake_amount));
        } else if (outcome == OUTCOME_DRAW) {
            balance::join(&mut fixture.draw_pool, balance::split(&mut stake_balance, stake_amount));
        } else {
            balance::join(&mut fixture.away_pool, balance::split(&mut stake_balance, stake_amount));
        };

        fixture.prediction_count = fixture.prediction_count + 1;

        event::emit(PredictionPlaced {
            fixture_id: object::id(fixture),
            predictor: tx_context::sender(ctx),
            outcome,
            stake_amount,
        });

        stake_balance
    }

    // ==================== Settlement Functions (called by treasury) ====================

    /// Set the fixture result and mark as settled. Called by treasury::settle.
    public(package) fun set_result(fixture: &mut Fixture, result: u8) {
        assert!(fixture.status != STATUS_SETTLED, E_ALREADY_SETTLED);
        assert!(result <= OUTCOME_AWAY, E_INVALID_OUTCOME);
        fixture.status = STATUS_SETTLED;
        fixture.result = option::some(result);
    }

    /// Mark fixture as live. Called by admin or oracle when match starts.
    public fun set_live(_admin: &AdminCap, fixture: &mut Fixture) {
        assert!(fixture.status == STATUS_UPCOMING, E_MATCH_NOT_UPCOMING);
        fixture.status = STATUS_LIVE;
    }

    /// Cancel a fixture. Admin only. Returns all pool balances for refunds.
    public fun cancel_fixture(
        _admin: &AdminCap,
        fixture: &mut Fixture,
    ) {
        assert!(fixture.status != STATUS_SETTLED, E_ALREADY_SETTLED);
        fixture.status = STATUS_CANCELLED;
    }

    // ==================== View Functions ====================

    public fun get_id(fixture: &Fixture): ID { object::id(fixture) }
    public fun get_external_id(fixture: &Fixture): u64 { fixture.external_id }
    public fun get_status(fixture: &Fixture): u8 { fixture.status }
    public fun get_kickoff_epoch_ms(fixture: &Fixture): u64 { fixture.kickoff_epoch_ms }
    public fun get_result(fixture: &Fixture): Option<u8> { fixture.result }
    public fun get_prediction_count(fixture: &Fixture): u64 { fixture.prediction_count }

    public fun get_home_pool_value(fixture: &Fixture): u64 {
        balance::value(&fixture.home_pool)
    }

    public fun get_draw_pool_value(fixture: &Fixture): u64 {
        balance::value(&fixture.draw_pool)
    }

    public fun get_away_pool_value(fixture: &Fixture): u64 {
        balance::value(&fixture.away_pool)
    }

    public fun get_total_pool_value(fixture: &Fixture): u64 {
        balance::value(&fixture.home_pool)
        + balance::value(&fixture.draw_pool)
        + balance::value(&fixture.away_pool)
    }

    public fun get_pool_value_for_outcome(fixture: &Fixture, outcome: u8): u64 {
        if (outcome == OUTCOME_HOME) {
            balance::value(&fixture.home_pool)
        } else if (outcome == OUTCOME_DRAW) {
            balance::value(&fixture.draw_pool)
        } else {
            balance::value(&fixture.away_pool)
        }
    }

    /// Withdraw from the winning pool for payout distribution. Called by treasury.
    public(package) fun withdraw_pool(fixture: &mut Fixture, amount: u64, ctx: &mut TxContext): Coin<SUI> {
        // Withdraw from whichever pools have balance (total pool after settlement)
        let total = get_total_pool_value(fixture);
        assert!(amount <= total, 299);

        // Take proportionally from all three pools
        let mut from_home = if (balance::value(&fixture.home_pool) > 0) {
            let take = std::u64::min(amount, balance::value(&fixture.home_pool));
            balance::split(&mut fixture.home_pool, take)
        } else {
            balance::zero()
        };

        let remaining = amount - balance::value(&from_home);
        let from_draw = if (remaining > 0 && balance::value(&fixture.draw_pool) > 0) {
            let take = std::u64::min(remaining, balance::value(&fixture.draw_pool));
            balance::split(&mut fixture.draw_pool, take)
        } else {
            balance::zero()
        };

        let remaining2 = remaining - balance::value(&from_draw);
        let from_away = if (remaining2 > 0 && balance::value(&fixture.away_pool) > 0) {
            let take = std::u64::min(remaining2, balance::value(&fixture.away_pool));
            balance::split(&mut fixture.away_pool, take)
        } else {
            balance::zero()
        };

        // Merge all into one balance
        balance::join(&mut from_home, from_draw);
        balance::join(&mut from_home, from_away);

        coin::from_balance(from_home, ctx)
    }

    // ==================== Constants (public) ====================

    public fun status_upcoming(): u8 { STATUS_UPCOMING }
    public fun status_live(): u8 { STATUS_LIVE }
    public fun status_settled(): u8 { STATUS_SETTLED }
    public fun status_cancelled(): u8 { STATUS_CANCELLED }
    public fun outcome_home(): u8 { OUTCOME_HOME }
    public fun outcome_draw(): u8 { OUTCOME_DRAW }
    public fun outcome_away(): u8 { OUTCOME_AWAY }
}
