#[test_only]
module prediction_game::prediction_game_tests {
    use sui::test_scenario::{Self as ts, Scenario};
    use sui::clock::{Self, Clock};
    use sui::coin::{Self, Coin};
    use sui::sui::SUI;

    use prediction_game::admin::{Self, AdminCap, OracleCap};
    use prediction_game::fixture::{Self, Fixture};
    use prediction_game::prediction::{Self, Prediction};
    use prediction_game::oracle;
    use prediction_game::treasury;
    use prediction_game::season::{Self, Season};

    // ==================== Test Addresses ====================
    const ADMIN_ADDR: address = @0xAD;
    const ORACLE_ADDR: address = @0x0AC;
    const USER_A: address = @0xA;
    const USER_B: address = @0xB;
    const USER_C: address = @0xC;

    // ==================== Helpers ====================

    fun create_test_clock(scenario: &mut Scenario): Clock {
        clock::create_for_testing(ts::ctx(scenario))
    }

    fun set_clock_ms(clock: &mut Clock, ms: u64) {
        clock::set_for_testing(clock, ms);
    }

    fun mint_sui(amount: u64, scenario: &mut Scenario): Coin<SUI> {
        coin::mint_for_testing<SUI>(amount, ts::ctx(scenario))
    }

    /// Setup: create AdminCap, OracleCap, Season, and a Fixture
    fun setup_fixture(
        scenario: &mut Scenario,
        clock: &mut Clock,
        kickoff_ms: u64,
    ) {
        // Admin creates caps
        ts::next_tx(scenario, ADMIN_ADDR);
        {
            let admin_cap = admin::create_test_admin_cap(ts::ctx(scenario));
            let oracle_cap = admin::create_test_oracle_cap(ts::ctx(scenario));

            // Create season
            season::create_season(
                &admin_cap,
                std::string::utf8(b"Test Season 2026"),
                0,
                999999999999,
                clock,
                ts::ctx(scenario),
            );

            sui::transfer::public_transfer(admin_cap, ADMIN_ADDR);
            sui::transfer::public_transfer(oracle_cap, ORACLE_ADDR);
        };

        // Create fixture
        ts::next_tx(scenario, ADMIN_ADDR);
        {
            let admin_cap = ts::take_from_sender<AdminCap>(scenario);
            let season = ts::take_shared<Season>(scenario);
            let season_id = season::get_id(&season);

            fixture::create_fixture(
                &admin_cap,
                12345,
                std::string::utf8(b"New Zealand"),
                std::string::utf8(b"Australia"),
                std::string::utf8(b"Rugby Championship"),
                kickoff_ms,
                season_id,
                clock,
                ts::ctx(scenario),
            );

            ts::return_to_sender(scenario, admin_cap);
            ts::return_shared(season);
        };
    }

    // ==================== Admin Tests ====================

    #[test]
    fun test_admin_cap_creation() {
        let mut scenario_val = ts::begin(ADMIN_ADDR);
        let scenario = &mut scenario_val;

        let admin_cap = admin::create_test_admin_cap(ts::ctx(scenario));
        let oracle_cap = admin::create_test_oracle_cap(ts::ctx(scenario));

        admin::destroy_admin_cap(admin_cap);
        admin::destroy_oracle_cap(oracle_cap);
        ts::end(scenario_val);
    }

    #[test]
    fun test_oracle_cap_transfer() {
        let mut scenario_val = ts::begin(ADMIN_ADDR);
        let scenario = &mut scenario_val;

        let admin_cap = admin::create_test_admin_cap(ts::ctx(scenario));
        admin::create_oracle_cap(&admin_cap, ORACLE_ADDR, ts::ctx(scenario));

        // Verify oracle cap was transferred
        ts::next_tx(scenario, ORACLE_ADDR);
        {
            let oracle_cap = ts::take_from_sender<OracleCap>(scenario);
            ts::return_to_sender(scenario, oracle_cap);
        };

        admin::destroy_admin_cap(admin_cap);
        ts::end(scenario_val);
    }

    // ==================== Fixture Tests ====================

    #[test]
    fun test_create_fixture() {
        let mut scenario_val = ts::begin(ADMIN_ADDR);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        setup_fixture(scenario, &mut clock, 1000000);

        // Verify fixture exists and is upcoming
        ts::next_tx(scenario, ADMIN_ADDR);
        {
            let fixture = ts::take_shared<Fixture>(scenario);
            assert!(fixture::get_status(&fixture) == fixture::status_upcoming());
            assert!(fixture::get_external_id(&fixture) == 12345);
            assert!(fixture::get_prediction_count(&fixture) == 0);
            assert!(fixture::get_total_pool_value(&fixture) == 0);
            ts::return_shared(fixture);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    // ==================== Clock Guard Tests ====================

    #[test]
    fun test_prediction_before_kickoff_succeeds() {
        let mut scenario_val = ts::begin(ADMIN_ADDR);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        // Kickoff at 1000000ms
        setup_fixture(scenario, &mut clock, 1000000);

        // Clock at 500000 (before kickoff) — should succeed
        set_clock_ms(&mut clock, 500000);

        ts::next_tx(scenario, USER_A);
        {
            let mut fixture = ts::take_shared<Fixture>(scenario);
            let stake = mint_sui(100, scenario);

            prediction::create_prediction(
                &mut fixture,
                fixture::outcome_home(),
                stake,
                &clock,
                ts::ctx(scenario),
            );

            assert!(fixture::get_prediction_count(&fixture) == 1);
            assert!(fixture::get_home_pool_value(&fixture) == 100);

            ts::return_shared(fixture);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test, expected_failure(abort_code = prediction_game::fixture::E_MATCH_STARTED)]
    fun test_prediction_after_kickoff_fails() {
        let mut scenario_val = ts::begin(ADMIN_ADDR);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        // Kickoff at 1000000ms
        setup_fixture(scenario, &mut clock, 1000000);

        // Clock at 2000000 (AFTER kickoff) — should abort
        set_clock_ms(&mut clock, 2000000);

        ts::next_tx(scenario, USER_A);
        {
            let mut fixture = ts::take_shared<Fixture>(scenario);
            let stake = mint_sui(100, scenario);

            // This should abort with E_MATCH_STARTED
            prediction::create_prediction(
                &mut fixture,
                fixture::outcome_home(),
                stake,
                &clock,
                ts::ctx(scenario),
            );

            ts::return_shared(fixture);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    // ==================== Oracle Tests ====================

    #[test, expected_failure(abort_code = prediction_game::oracle::E_TOO_EARLY)]
    fun test_oracle_before_kickoff_fails() {
        let mut scenario_val = ts::begin(ADMIN_ADDR);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        // Kickoff at 1000000
        setup_fixture(scenario, &mut clock, 1000000);

        // Clock at 500000 (before kickoff) — oracle should fail
        set_clock_ms(&mut clock, 500000);

        ts::next_tx(scenario, ORACLE_ADDR);
        {
            let oracle_cap = ts::take_from_sender<OracleCap>(scenario);
            let fixture = ts::take_shared<Fixture>(scenario);

            // Should abort with E_TOO_EARLY
            let result = oracle::post_result(
                &oracle_cap,
                &fixture,
                fixture::outcome_home(),
                &clock,
                ts::ctx(scenario),
            );

            // Won't reach here
            let (_, _, _) = oracle::consume(result);

            ts::return_to_sender(scenario, oracle_cap);
            ts::return_shared(fixture);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test]
    fun test_oracle_after_kickoff_succeeds() {
        let mut scenario_val = ts::begin(ADMIN_ADDR);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        setup_fixture(scenario, &mut clock, 1000000);

        // Clock past kickoff
        set_clock_ms(&mut clock, 2000000);

        ts::next_tx(scenario, ORACLE_ADDR);
        {
            let oracle_cap = ts::take_from_sender<OracleCap>(scenario);
            let fixture = ts::take_shared<Fixture>(scenario);

            let result = oracle::post_result(
                &oracle_cap,
                &fixture,
                fixture::outcome_home(),
                &clock,
                ts::ctx(scenario),
            );

            // Consume hot potato (required — otherwise tx fails)
            let (fixture_id, outcome, _ts) = oracle::consume(result);
            assert!(outcome == fixture::outcome_home());
            assert!(fixture_id == fixture::get_id(&fixture));

            ts::return_to_sender(scenario, oracle_cap);
            ts::return_shared(fixture);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    // ==================== Double Settlement Tests ====================

    #[test, expected_failure(abort_code = prediction_game::oracle::E_ALREADY_SETTLED)]
    fun test_double_settlement_rejected() {
        let mut scenario_val = ts::begin(ADMIN_ADDR);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        setup_fixture(scenario, &mut clock, 1000000);
        set_clock_ms(&mut clock, 500000);

        // Place a prediction
        ts::next_tx(scenario, USER_A);
        {
            let mut fixture = ts::take_shared<Fixture>(scenario);
            let stake = mint_sui(100, scenario);
            prediction::create_prediction(&mut fixture, fixture::outcome_home(), stake, &clock, ts::ctx(scenario));
            ts::return_shared(fixture);
        };

        // First settlement (should succeed)
        set_clock_ms(&mut clock, 2000000);

        ts::next_tx(scenario, ORACLE_ADDR);
        {
            let oracle_cap = ts::take_from_sender<OracleCap>(scenario);
            let mut fixture = ts::take_shared<Fixture>(scenario);
            let mut pred = ts::take_from_address<Prediction>(scenario, USER_A);
            let mut preds = vector[pred];

            let result = oracle::post_result(&oracle_cap, &fixture, fixture::outcome_home(), &clock, ts::ctx(scenario));
            treasury::settle(&mut fixture, result, &mut preds, ts::ctx(scenario));

            let pred_back = preds.pop_back();
            preds.destroy_empty();
            sui::transfer::public_transfer(pred_back, USER_A);
            ts::return_to_sender(scenario, oracle_cap);
            ts::return_shared(fixture);
        };

        // Second settlement attempt (should abort with E_ALREADY_SETTLED)
        ts::next_tx(scenario, ORACLE_ADDR);
        {
            let oracle_cap = ts::take_from_sender<OracleCap>(scenario);
            let fixture = ts::take_shared<Fixture>(scenario);

            // This should abort
            let result = oracle::post_result(&oracle_cap, &fixture, fixture::outcome_away(), &clock, ts::ctx(scenario));
            let (_, _, _) = oracle::consume(result);

            ts::return_to_sender(scenario, oracle_cap);
            ts::return_shared(fixture);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    // ==================== Settlement Math Tests ====================

    #[test]
    fun test_settlement_payout_single_winner() {
        let mut scenario_val = ts::begin(ADMIN_ADDR);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        setup_fixture(scenario, &mut clock, 1000000);
        set_clock_ms(&mut clock, 500000);

        // User A bets 100 on home
        ts::next_tx(scenario, USER_A);
        {
            let mut fixture = ts::take_shared<Fixture>(scenario);
            let stake = mint_sui(100, scenario);
            prediction::create_prediction(&mut fixture, fixture::outcome_home(), stake, &clock, ts::ctx(scenario));
            ts::return_shared(fixture);
        };

        // User B bets 200 on away
        ts::next_tx(scenario, USER_B);
        {
            let mut fixture = ts::take_shared<Fixture>(scenario);
            let stake = mint_sui(200, scenario);
            prediction::create_prediction(&mut fixture, fixture::outcome_away(), stake, &clock, ts::ctx(scenario));
            ts::return_shared(fixture);
        };

        // Settle: home wins. User A gets entire pool (300).
        set_clock_ms(&mut clock, 2000000);

        ts::next_tx(scenario, ORACLE_ADDR);
        {
            let oracle_cap = ts::take_from_sender<OracleCap>(scenario);
            let mut fixture = ts::take_shared<Fixture>(scenario);

            let pred_a = ts::take_from_address<Prediction>(scenario, USER_A);
            let pred_b = ts::take_from_address<Prediction>(scenario, USER_B);
            let mut preds = vector[pred_a, pred_b];

            let result = oracle::post_result(&oracle_cap, &fixture, fixture::outcome_home(), &clock, ts::ctx(scenario));
            treasury::settle(&mut fixture, result, &mut preds, ts::ctx(scenario));

            // Verify: User A (home) won, User B (away) lost
            let settled_b = preds.pop_back();
            let settled_a = preds.pop_back();
            preds.destroy_empty();

            assert!(prediction::get_status(&settled_a) == prediction::status_won());
            assert!(prediction::get_payout(&settled_a) == 300); // 100/100 * 300 = 300
            assert!(prediction::get_status(&settled_b) == prediction::status_lost());
            assert!(prediction::get_payout(&settled_b) == 0);

            sui::transfer::public_transfer(settled_a, USER_A);
            sui::transfer::public_transfer(settled_b, USER_B);
            ts::return_to_sender(scenario, oracle_cap);
            ts::return_shared(fixture);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test]
    fun test_settlement_payout_multiple_winners() {
        let mut scenario_val = ts::begin(ADMIN_ADDR);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        setup_fixture(scenario, &mut clock, 1000000);
        set_clock_ms(&mut clock, 500000);

        // User A bets 100 on home
        ts::next_tx(scenario, USER_A);
        {
            let mut fixture = ts::take_shared<Fixture>(scenario);
            let stake = mint_sui(100, scenario);
            prediction::create_prediction(&mut fixture, fixture::outcome_home(), stake, &clock, ts::ctx(scenario));
            ts::return_shared(fixture);
        };

        // User B bets 300 on home (same outcome as A)
        ts::next_tx(scenario, USER_B);
        {
            let mut fixture = ts::take_shared<Fixture>(scenario);
            let stake = mint_sui(300, scenario);
            prediction::create_prediction(&mut fixture, fixture::outcome_home(), stake, &clock, ts::ctx(scenario));
            ts::return_shared(fixture);
        };

        // User C bets 600 on away (loser)
        ts::next_tx(scenario, USER_C);
        {
            let mut fixture = ts::take_shared<Fixture>(scenario);
            let stake = mint_sui(600, scenario);
            prediction::create_prediction(&mut fixture, fixture::outcome_away(), stake, &clock, ts::ctx(scenario));
            ts::return_shared(fixture);
        };

        // Total pool = 1000. Home pool = 400. Away pool = 600.
        // Home wins → User A gets 100/400 * 1000 = 250, User B gets 300/400 * 1000 = 750
        set_clock_ms(&mut clock, 2000000);

        ts::next_tx(scenario, ORACLE_ADDR);
        {
            let oracle_cap = ts::take_from_sender<OracleCap>(scenario);
            let mut fixture = ts::take_shared<Fixture>(scenario);

            let pred_a = ts::take_from_address<Prediction>(scenario, USER_A);
            let pred_b = ts::take_from_address<Prediction>(scenario, USER_B);
            let pred_c = ts::take_from_address<Prediction>(scenario, USER_C);
            let mut preds = vector[pred_a, pred_b, pred_c];

            let result = oracle::post_result(&oracle_cap, &fixture, fixture::outcome_home(), &clock, ts::ctx(scenario));
            treasury::settle(&mut fixture, result, &mut preds, ts::ctx(scenario));

            let settled_c = preds.pop_back();
            let settled_b = preds.pop_back();
            let settled_a = preds.pop_back();
            preds.destroy_empty();

            // Verify proportional payouts
            assert!(prediction::get_status(&settled_a) == prediction::status_won());
            assert!(prediction::get_payout(&settled_a) == 250); // 100/400 * 1000

            assert!(prediction::get_status(&settled_b) == prediction::status_won());
            assert!(prediction::get_payout(&settled_b) == 750); // 300/400 * 1000

            assert!(prediction::get_status(&settled_c) == prediction::status_lost());
            assert!(prediction::get_payout(&settled_c) == 0);

            // sum(payouts) = 250 + 750 = 1000 = total_pool ✓
            assert!(prediction::get_payout(&settled_a) + prediction::get_payout(&settled_b) == 1000);

            sui::transfer::public_transfer(settled_a, USER_A);
            sui::transfer::public_transfer(settled_b, USER_B);
            sui::transfer::public_transfer(settled_c, USER_C);
            ts::return_to_sender(scenario, oracle_cap);
            ts::return_shared(fixture);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    // ==================== Invalid Outcome Tests ====================

    #[test, expected_failure(abort_code = prediction_game::fixture::E_INVALID_OUTCOME)]
    fun test_invalid_outcome_rejected() {
        let mut scenario_val = ts::begin(ADMIN_ADDR);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        setup_fixture(scenario, &mut clock, 1000000);
        set_clock_ms(&mut clock, 500000);

        ts::next_tx(scenario, USER_A);
        {
            let mut fixture = ts::take_shared<Fixture>(scenario);
            let stake = mint_sui(100, scenario);

            // Outcome 5 is invalid (only 0, 1, 2 allowed)
            prediction::create_prediction(&mut fixture, 5, stake, &clock, ts::ctx(scenario));

            ts::return_shared(fixture);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test, expected_failure(abort_code = prediction_game::fixture::E_ZERO_STAKE)]
    fun test_zero_stake_rejected() {
        let mut scenario_val = ts::begin(ADMIN_ADDR);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        setup_fixture(scenario, &mut clock, 1000000);
        set_clock_ms(&mut clock, 500000);

        ts::next_tx(scenario, USER_A);
        {
            let mut fixture = ts::take_shared<Fixture>(scenario);
            let stake = mint_sui(0, scenario);

            prediction::create_prediction(&mut fixture, fixture::outcome_home(), stake, &clock, ts::ctx(scenario));

            ts::return_shared(fixture);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    // ==================== Season Tests ====================

    #[test]
    fun test_create_season() {
        let mut scenario_val = ts::begin(ADMIN_ADDR);
        let scenario = &mut scenario_val;
        let clock = create_test_clock(scenario);

        ts::next_tx(scenario, ADMIN_ADDR);
        {
            let admin_cap = admin::create_test_admin_cap(ts::ctx(scenario));

            season::create_season(
                &admin_cap,
                std::string::utf8(b"Rugby Championship 2026"),
                0,
                999999999999,
                &clock,
                ts::ctx(scenario),
            );

            admin::destroy_admin_cap(admin_cap);
        };

        ts::next_tx(scenario, ADMIN_ADDR);
        {
            let season = ts::take_shared<Season>(scenario);
            assert!(season::is_active(&season) == true);
            assert!(season::get_fixture_count(&season) == 0);
            ts::return_shared(season);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }
}
