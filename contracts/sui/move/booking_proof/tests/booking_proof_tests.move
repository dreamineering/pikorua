#[test_only]
module booking_proof::booking_proof_tests {
    use booking_proof::booking_proof::{Self, BookingProofAnchor};
    use sui::clock;
    use sui::test_scenario;

    const PRINCIPAL: address = @0xA11CE;
    const AGENT: address = @0xA6E17;
    const ATTACKER: address = @0xBAD;

    fun approved_scenario(): test_scenario::Scenario {
        let mut scenario = test_scenario::begin(PRINCIPAL);
        let clock = clock::create_for_testing(scenario.ctx());
        booking_proof::create_anchor(AGENT, 1, b"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", 10_000, b"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", &clock, scenario.ctx());
        test_scenario::next_tx(&mut scenario, PRINCIPAL);
        let mut anchor = test_scenario::take_shared<BookingProofAnchor>(&scenario);
        booking_proof::approve(&mut anchor, b"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", &clock, scenario.ctx());
        test_scenario::return_shared(anchor);
        clock::destroy_for_testing(clock);
        scenario
    }

    #[test]
    fun principal_approval_and_one_time_agent_consumption() {
        let mut scenario = approved_scenario();
        let clock = clock::create_for_testing(scenario.ctx());
        test_scenario::next_tx(&mut scenario, AGENT);
        let mut anchor = test_scenario::take_shared<BookingProofAnchor>(&scenario);
        booking_proof::consume(&mut anchor, b"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", &clock, scenario.ctx());
        assert!(booking_proof::state(&anchor) == 3);
        booking_proof::attach_execution_receipt(&mut anchor, b"cccccccccccccccccccccccccccccccc", &clock, scenario.ctx());
        assert!(booking_proof::state(&anchor) == 4);
        test_scenario::return_shared(anchor);
        clock::destroy_for_testing(clock);
        test_scenario::end(scenario);
    }

    #[test, expected_failure(abort_code = 1, location = booking_proof)]
    fun unauthorized_approval_is_rejected() {
        let mut scenario = test_scenario::begin(PRINCIPAL);
        let clock = clock::create_for_testing(scenario.ctx());
        booking_proof::create_anchor(AGENT, 1, b"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", 10_000, b"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", &clock, scenario.ctx());
        test_scenario::next_tx(&mut scenario, ATTACKER);
        let mut anchor = test_scenario::take_shared<BookingProofAnchor>(&scenario);
        booking_proof::approve(&mut anchor, b"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", &clock, scenario.ctx());
        abort 99
    }

    #[test, expected_failure(abort_code = 1, location = booking_proof)]
    fun agent_self_approval_is_rejected() {
        let mut scenario = test_scenario::begin(PRINCIPAL);
        let clock = clock::create_for_testing(scenario.ctx());
        booking_proof::create_anchor(AGENT, 1, b"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", 10_000, b"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", &clock, scenario.ctx());
        test_scenario::next_tx(&mut scenario, AGENT);
        let mut anchor = test_scenario::take_shared<BookingProofAnchor>(&scenario);
        booking_proof::approve(&mut anchor, b"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", &clock, scenario.ctx());
        abort 99
    }

    #[test, expected_failure(abort_code = 8, location = booking_proof)]
    fun agent_cannot_be_the_human_principal() {
        let mut scenario = test_scenario::begin(PRINCIPAL);
        let clock = clock::create_for_testing(scenario.ctx());
        booking_proof::create_anchor(PRINCIPAL, 1, b"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", 10_000, b"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", &clock, scenario.ctx());
        abort 99
    }

    #[test, expected_failure(abort_code = 5, location = booking_proof)]
    fun wrong_digest_is_rejected() {
        let mut scenario = test_scenario::begin(PRINCIPAL);
        let clock = clock::create_for_testing(scenario.ctx());
        booking_proof::create_anchor(AGENT, 1, b"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", 10_000, b"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", &clock, scenario.ctx());
        test_scenario::next_tx(&mut scenario, PRINCIPAL);
        let mut anchor = test_scenario::take_shared<BookingProofAnchor>(&scenario);
        booking_proof::approve(&mut anchor, b"dddddddddddddddddddddddddddddddd", &clock, scenario.ctx());
        abort 99
    }

    #[test, expected_failure(abort_code = 4, location = booking_proof)]
    fun expired_approval_is_rejected() {
        let mut scenario = test_scenario::begin(PRINCIPAL);
        let mut clock = clock::create_for_testing(scenario.ctx());
        booking_proof::create_anchor(AGENT, 1, b"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", 10_000, b"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", &clock, scenario.ctx());
        clock::increment_for_testing(&mut clock, 10_000);
        test_scenario::next_tx(&mut scenario, PRINCIPAL);
        let mut anchor = test_scenario::take_shared<BookingProofAnchor>(&scenario);
        booking_proof::approve(&mut anchor, b"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", &clock, scenario.ctx());
        abort 99
    }

    #[test, expected_failure(abort_code = 2, location = booking_proof)]
    fun wrong_agent_is_rejected() {
        let mut scenario = approved_scenario();
        let clock = clock::create_for_testing(scenario.ctx());
        test_scenario::next_tx(&mut scenario, ATTACKER);
        let mut anchor = test_scenario::take_shared<BookingProofAnchor>(&scenario);
        booking_proof::consume(&mut anchor, b"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", &clock, scenario.ctx());
        abort 99
    }

    #[test, expected_failure(abort_code = 6, location = booking_proof)]
    fun replay_nonce_mismatch_is_rejected() {
        let mut scenario = approved_scenario();
        let clock = clock::create_for_testing(scenario.ctx());
        test_scenario::next_tx(&mut scenario, AGENT);
        let mut anchor = test_scenario::take_shared<BookingProofAnchor>(&scenario);
        booking_proof::consume(&mut anchor, b"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee", &clock, scenario.ctx());
        abort 99
    }

    #[test, expected_failure(abort_code = 3, location = booking_proof)]
    fun duplicate_consumption_is_rejected() {
        let mut scenario = approved_scenario();
        let clock = clock::create_for_testing(scenario.ctx());
        test_scenario::next_tx(&mut scenario, AGENT);
        let mut anchor = test_scenario::take_shared<BookingProofAnchor>(&scenario);
        booking_proof::consume(&mut anchor, b"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", &clock, scenario.ctx());
        booking_proof::consume(&mut anchor, b"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", &clock, scenario.ctx());
        abort 99
    }

    #[test, expected_failure(abort_code = 3, location = booking_proof)]
    fun revocation_prevents_consumption() {
        let mut scenario = approved_scenario();
        let clock = clock::create_for_testing(scenario.ctx());
        test_scenario::next_tx(&mut scenario, PRINCIPAL);
        let mut anchor = test_scenario::take_shared<BookingProofAnchor>(&scenario);
        booking_proof::revoke(&mut anchor, &clock, scenario.ctx());
        test_scenario::return_shared(anchor);
        test_scenario::next_tx(&mut scenario, AGENT);
        let mut anchor = test_scenario::take_shared<BookingProofAnchor>(&scenario);
        booking_proof::consume(&mut anchor, b"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", &clock, scenario.ctx());
        abort 99
    }
}
