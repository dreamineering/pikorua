/// Prediction Module for Prediction Game
///
/// Manages user predictions as owned objects.
/// Each prediction is linked to a fixture and stores the user's stake amount.
/// Status transitions: pending -> won/lost (set during settlement).
module prediction_game::prediction {
    use sui::object::{Self, UID, ID};
    use sui::tx_context::{Self, TxContext};
    use sui::transfer;
    use sui::event;
    use sui::clock::{Self, Clock};
    use sui::balance::{Self, Balance};
    use sui::sui::SUI;
    use sui::coin::{Self, Coin};

    use prediction_game::fixture::{Self, Fixture};

    // ==================== Error Codes ====================
    const E_NOT_OWNER: u64 = 300;
    const E_ALREADY_SETTLED: u64 = 301;
    const E_NOT_WON: u64 = 302;

    // ==================== Status Constants ====================
    const STATUS_PENDING: u8 = 0;
    const STATUS_WON: u8 = 1;
    const STATUS_LOST: u8 = 2;

    // ==================== Data Structures ====================

    /// A user's prediction on a fixture outcome. Owned by the predictor.
    public struct Prediction has key, store {
        id: UID,
        fixture_id: ID,
        owner: address,
        outcome: u8,
        stake_amount: u64,
        payout_balance: Balance<SUI>,
        status: u8,
        payout: u64,
        created_at: u64,
    }

    // ==================== Events ====================

    public struct PredictionCreated has copy, drop {
        prediction_id: ID,
        fixture_id: ID,
        owner: address,
        outcome: u8,
        stake_amount: u64,
        timestamp: u64,
    }

    // ==================== Public Functions ====================

    /// Create a prediction by staking on a fixture outcome.
    public entry fun create_prediction(
        fixture: &mut Fixture,
        outcome: u8,
        stake: Coin<SUI>,
        clock: &Clock,
        ctx: &mut TxContext,
    ) {
        let stake_amount = coin::value(&stake);
        let fixture_id = fixture::get_id(fixture);

        // Place stake into fixture pool (enforces clock guard + validation)
        let remaining = fixture::place_stake(fixture, outcome, stake, clock, ctx);
        balance::destroy_zero(remaining);

        let prediction = Prediction {
            id: object::new(ctx),
            fixture_id,
            owner: tx_context::sender(ctx),
            outcome,
            stake_amount,
            payout_balance: balance::zero(),
            status: STATUS_PENDING,
            payout: 0,
            created_at: clock::timestamp_ms(clock),
        };

        event::emit(PredictionCreated {
            prediction_id: object::id(&prediction),
            fixture_id,
            owner: tx_context::sender(ctx),
            outcome,
            stake_amount,
            timestamp: clock::timestamp_ms(clock),
        });

        transfer::transfer(prediction, tx_context::sender(ctx));
    }

    // ==================== Settlement Functions (called by treasury) ====================

    /// Mark prediction as won and record payout amount.
    public(package) fun set_won(prediction: &mut Prediction, payout: u64) {
        assert!(prediction.status == STATUS_PENDING, E_ALREADY_SETTLED);
        prediction.status = STATUS_WON;
        prediction.payout = payout;
    }

    /// Mark prediction as lost.
    public(package) fun set_lost(prediction: &mut Prediction) {
        assert!(prediction.status == STATUS_PENDING, E_ALREADY_SETTLED);
        prediction.status = STATUS_LOST;
        prediction.payout = 0;
    }

    /// Deposit payout coins into prediction for winner to claim.
    public(package) fun deposit_payout(prediction: &mut Prediction, payout: Coin<SUI>) {
        let payout_bal = coin::into_balance(payout);
        balance::join(&mut prediction.payout_balance, payout_bal);
    }

    /// Winner claims their payout.
    public entry fun claim_payout(
        prediction: &mut Prediction,
        ctx: &mut TxContext,
    ) {
        assert!(prediction.owner == tx_context::sender(ctx), E_NOT_OWNER);
        assert!(prediction.status == STATUS_WON, E_NOT_WON);

        let amount = balance::value(&prediction.payout_balance);
        if (amount > 0) {
            let payout = coin::from_balance(
                balance::split(&mut prediction.payout_balance, amount),
                ctx,
            );
            transfer::public_transfer(payout, prediction.owner);
        };
    }

    // ==================== View Functions ====================

    public fun get_id(prediction: &Prediction): ID { object::id(prediction) }
    public fun get_fixture_id(prediction: &Prediction): ID { prediction.fixture_id }
    public fun get_owner(prediction: &Prediction): address { prediction.owner }
    public fun get_outcome(prediction: &Prediction): u8 { prediction.outcome }
    public fun get_status(prediction: &Prediction): u8 { prediction.status }
    public fun get_payout(prediction: &Prediction): u64 { prediction.payout }
    public fun get_created_at(prediction: &Prediction): u64 { prediction.created_at }
    public fun get_stake_amount(prediction: &Prediction): u64 { prediction.stake_amount }

    public fun get_payout_balance_value(prediction: &Prediction): u64 {
        balance::value(&prediction.payout_balance)
    }

    // ==================== Constants (public) ====================

    public fun status_pending(): u8 { STATUS_PENDING }
    public fun status_won(): u8 { STATUS_WON }
    public fun status_lost(): u8 { STATUS_LOST }

    // ==================== Test Helpers ====================

    #[test_only]
    public fun create_test_prediction(
        fixture_id: ID,
        outcome: u8,
        stake_amount: u64,
        ctx: &mut TxContext,
    ): Prediction {
        Prediction {
            id: object::new(ctx),
            fixture_id,
            owner: tx_context::sender(ctx),
            outcome,
            stake_amount,
            payout_balance: balance::zero(),
            status: STATUS_PENDING,
            payout: 0,
            created_at: 0,
        }
    }

    #[test_only]
    public fun destroy_test_prediction(prediction: Prediction) {
        let Prediction {
            id, fixture_id: _, owner: _, outcome: _,
            stake_amount: _, payout_balance, status: _, payout: _, created_at: _,
        } = prediction;
        balance::destroy_zero(payout_balance);
        object::delete(id);
    }
}
