#[test_only]
module rugby_frontier::frontier_tests {
    use rugby_frontier::frontier::{Self, Player, Site, Tool, ResourceBatch, MarketOrder};
    use sui::clock::{Self, Clock};
    use sui::coin::{Self, Coin};
    use sui::sui::SUI;
    use sui::test_scenario::{Self as ts, Scenario};

    const USER: address = @0xA;
    const BUYER: address = @0xB;
    const OTHER: address = @0xC;

    fun create_test_clock(scenario: &mut Scenario): Clock {
        clock::create_for_testing(ts::ctx(scenario))
    }

    fun mint_sui(amount: u64, scenario: &mut Scenario): Coin<SUI> {
        coin::mint_for_testing<SUI>(amount, ts::ctx(scenario))
    }

    fun share_test_site(scenario: &mut Scenario, risk_tier: u64, raw_yield: u64, durability_cost: u64) {
        frontier::create_test_site(risk_tier, raw_yield, durability_cost, ts::ctx(scenario));
    }

    fun onboard_user(scenario: &mut Scenario, user: address) {
        ts::next_tx(scenario, user);
        {
            frontier::onboard(ts::ctx(scenario));
        };
    }

    fun extract_resource(scenario: &mut Scenario, clock: &Clock, user: address) {
        ts::next_tx(scenario, user);
        {
            let mut player = ts::take_from_sender<Player>(scenario);
            let mut tool = ts::take_from_sender<Tool>(scenario);
            let site = ts::take_shared<Site>(scenario);

            frontier::extract(&mut player, &site, &mut tool, clock, ts::ctx(scenario));

            ts::return_to_sender(scenario, player);
            ts::return_to_sender(scenario, tool);
            ts::return_shared(site);
        };
    }

    #[test]
    fun onboard_mints_player_and_starter_tool() {
        let mut scenario_val = ts::begin(USER);
        let scenario = &mut scenario_val;

        onboard_user(scenario, USER);

        ts::next_tx(scenario, USER);
        {
            let player = ts::take_from_sender<Player>(scenario);
            let tool = ts::take_from_sender<Tool>(scenario);

            assert!(frontier::player_owner(&player) == USER, 0);
            assert!(frontier::tool_owner(&tool) == USER, 1);
            assert!(frontier::tool_tier(&tool) == 1, 2);
            assert!(frontier::tool_durability(&tool) == frontier::tool_max_durability(&tool), 3);

            ts::return_to_sender(scenario, player);
            ts::return_to_sender(scenario, tool);
        };

        ts::end(scenario_val);
    }

    #[test]
    fun extract_mints_resource_batch_and_wears_tool() {
        let mut scenario_val = ts::begin(USER);
        let scenario = &mut scenario_val;
        let clock = create_test_clock(scenario);

        share_test_site(scenario, 2, 9, 3);
        onboard_user(scenario, USER);
        extract_resource(scenario, &clock, USER);

        ts::next_tx(scenario, USER);
        {
            let batch = ts::take_from_sender<ResourceBatch>(scenario);
            let tool = ts::take_from_sender<Tool>(scenario);

            assert!(frontier::resource_owner(&batch) == USER, 0);
            assert!(frontier::resource_amount(&batch) == 9, 1);
            assert!(!frontier::resource_refined(&batch), 2);
            assert!(frontier::tool_durability(&tool) == 7, 3);

            ts::return_to_sender(scenario, batch);
            ts::return_to_sender(scenario, tool);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test]
    fun refine_repair_and_upgrade_consume_resources() {
        let mut scenario_val = ts::begin(USER);
        let scenario = &mut scenario_val;
        let clock = create_test_clock(scenario);

        share_test_site(scenario, 1, 5, 2);
        onboard_user(scenario, USER);
        extract_resource(scenario, &clock, USER);

        ts::next_tx(scenario, USER);
        {
            let player = ts::take_from_sender<Player>(scenario);
            let batch = ts::take_from_sender<ResourceBatch>(scenario);

            frontier::refine(&player, batch, 42, ts::ctx(scenario));

            ts::return_to_sender(scenario, player);
        };

        ts::next_tx(scenario, USER);
        {
            let player = ts::take_from_sender<Player>(scenario);
            let mut tool = ts::take_from_sender<Tool>(scenario);
            let batch = ts::take_from_sender<ResourceBatch>(scenario);

            assert!(frontier::resource_refined(&batch), 0);
            frontier::upgrade(&player, &mut tool, batch, ts::ctx(scenario));
            assert!(frontier::tool_tier(&tool) == 2, 1);
            assert!(frontier::tool_durability(&tool) == frontier::tool_max_durability(&tool), 2);

            ts::return_to_sender(scenario, player);
            ts::return_to_sender(scenario, tool);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test]
    fun repair_consumes_resource_and_restores_tool_durability() {
        let mut scenario_val = ts::begin(USER);
        let scenario = &mut scenario_val;
        let clock = create_test_clock(scenario);

        share_test_site(scenario, 1, 5, 4);
        onboard_user(scenario, USER);
        extract_resource(scenario, &clock, USER);

        ts::next_tx(scenario, USER);
        {
            let player = ts::take_from_sender<Player>(scenario);
            let mut tool = ts::take_from_sender<Tool>(scenario);
            let batch = ts::take_from_sender<ResourceBatch>(scenario);

            assert!(frontier::tool_durability(&tool) == 6, 0);
            frontier::repair(&player, &mut tool, batch, ts::ctx(scenario));
            assert!(frontier::tool_durability(&tool) == frontier::tool_max_durability(&tool), 1);

            ts::return_to_sender(scenario, player);
            ts::return_to_sender(scenario, tool);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test]
    fun list_and_fill_market_order_round_trips_resources() {
        let mut scenario_val = ts::begin(USER);
        let scenario = &mut scenario_val;
        let clock = create_test_clock(scenario);

        share_test_site(scenario, 1, 5, 1);
        onboard_user(scenario, USER);
        extract_resource(scenario, &clock, USER);

        ts::next_tx(scenario, USER);
        {
            let player = ts::take_from_sender<Player>(scenario);
            let batch = ts::take_from_sender<ResourceBatch>(scenario);

            frontier::list_market_order(&player, batch, 100, ts::ctx(scenario));

            ts::return_to_sender(scenario, player);
        };

        onboard_user(scenario, BUYER);

        ts::next_tx(scenario, BUYER);
        {
            let player = ts::take_from_sender<Player>(scenario);
            let order = ts::take_shared<MarketOrder>(scenario);
            let payment = mint_sui(100, scenario);

            assert!(frontier::market_order_price(&order) == 100, 0);
            frontier::fill_market_order(&player, order, payment, &clock, ts::ctx(scenario));

            ts::return_to_sender(scenario, player);
        };

        ts::next_tx(scenario, BUYER);
        {
            let batch = ts::take_from_sender<ResourceBatch>(scenario);
            assert!(frontier::resource_owner(&batch) == BUYER, 1);
            assert!(frontier::resource_amount(&batch) == 5, 2);
            ts::return_to_sender(scenario, batch);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test]
    fun cancel_market_order_returns_resource_to_seller() {
        let mut scenario_val = ts::begin(USER);
        let scenario = &mut scenario_val;
        let clock = create_test_clock(scenario);

        share_test_site(scenario, 1, 5, 1);
        onboard_user(scenario, USER);
        extract_resource(scenario, &clock, USER);

        ts::next_tx(scenario, USER);
        {
            let player = ts::take_from_sender<Player>(scenario);
            let batch = ts::take_from_sender<ResourceBatch>(scenario);

            frontier::list_market_order(&player, batch, 100, ts::ctx(scenario));

            ts::return_to_sender(scenario, player);
        };

        ts::next_tx(scenario, USER);
        {
            let player = ts::take_from_sender<Player>(scenario);
            let order = ts::take_shared<MarketOrder>(scenario);

            frontier::cancel_market_order(&player, order, ts::ctx(scenario));

            ts::return_to_sender(scenario, player);
        };

        ts::next_tx(scenario, USER);
        {
            let batch = ts::take_from_sender<ResourceBatch>(scenario);
            assert!(frontier::resource_owner(&batch) == USER, 0);
            assert!(frontier::resource_amount(&batch) == 5, 1);
            ts::return_to_sender(scenario, batch);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test, expected_failure(abort_code = rugby_frontier::frontier::E_NOT_OWNER)]
    fun non_owner_cannot_extract_with_another_players_tool() {
        let mut scenario_val = ts::begin(USER);
        let scenario = &mut scenario_val;
        let clock = create_test_clock(scenario);

        share_test_site(scenario, 1, 5, 1);
        onboard_user(scenario, USER);

        ts::next_tx(scenario, OTHER);
        {
            let mut player = ts::take_from_address<Player>(scenario, USER);
            let mut tool = ts::take_from_address<Tool>(scenario, USER);
            let site = ts::take_shared<Site>(scenario);

            frontier::extract(&mut player, &site, &mut tool, &clock, ts::ctx(scenario));

            ts::return_to_address(USER, player);
            ts::return_to_address(USER, tool);
            ts::return_shared(site);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }
}
