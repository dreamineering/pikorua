/// Test-only evidence anchor for the agentic-booking experiment.
///
/// The object proves state transitions over opaque, salted commitments. It does
/// not contain booking content and does not claim payment, provider fulfilment,
/// or beneficiary outcome. The principal remains the authority owner.
module booking_proof::booking_proof {
    use sui::clock::Clock;
    use sui::event;

    const E_NOT_PRINCIPAL: u64 = 1;
    const E_NOT_AGENT: u64 = 2;
    const E_INVALID_STATE: u64 = 3;
    const E_EXPIRED: u64 = 4;
    const E_WRONG_COMMITMENT: u64 = 5;
    const E_WRONG_NONCE: u64 = 6;
    const E_AGENT_IS_PRINCIPAL: u64 = 8;
    const E_UNSUPPORTED_SCHEMA: u64 = 9;
    const E_INVALID_DIGEST: u64 = 10;

    const STATE_ANCHORED: u8 = 0;
    const STATE_APPROVED: u8 = 1;
    const STATE_REVOKED: u8 = 2;
    const STATE_CONSUMED: u8 = 3;
    const STATE_RECEIPTED: u8 = 4;

    public struct BookingProofAnchor has key, store {
        id: UID,
        principal: address,
        named_agent: address,
        schema_version: u16,
        commitment: vector<u8>,
        expiry_ms: u64,
        replay_nonce: vector<u8>,
        state: u8,
        receipt_reference: vector<u8>,
    }

    /// Events intentionally expose identifiers and lifecycle state only.
    public struct AnchorTransition has copy, drop {
        anchor_id: ID,
        schema_version: u16,
        state: u8,
        timestamp_ms: u64,
    }

    public fun create_anchor(
        named_agent: address,
        schema_version: u16,
        commitment: vector<u8>,
        expiry_ms: u64,
        replay_nonce: vector<u8>,
        clock: &Clock,
        ctx: &mut TxContext,
    ) {
        assert!(named_agent != tx_context::sender(ctx), E_AGENT_IS_PRINCIPAL);
        assert!(schema_version == 1, E_UNSUPPORTED_SCHEMA);
        assert!(commitment.length() == 32, E_INVALID_DIGEST);
        assert!(replay_nonce.length() == 32, E_INVALID_DIGEST);
        let now = clock.timestamp_ms();
        assert!(now < expiry_ms, E_EXPIRED);
        let anchor = BookingProofAnchor {
            id: object::new(ctx),
            principal: tx_context::sender(ctx),
            named_agent,
            schema_version,
            commitment,
            expiry_ms,
            replay_nonce,
            state: STATE_ANCHORED,
            receipt_reference: vector[],
        };
        emit_transition(&anchor, now);
        transfer::share_object(anchor);
    }

    /// Approval must be a fresh transaction signed by the human principal.
    public fun approve(
        anchor: &mut BookingProofAnchor,
        expected_commitment: vector<u8>,
        clock: &Clock,
        ctx: &TxContext,
    ) {
        assert!(tx_context::sender(ctx) == anchor.principal, E_NOT_PRINCIPAL);
        assert!(anchor.state == STATE_ANCHORED, E_INVALID_STATE);
        let now = clock.timestamp_ms();
        assert!(now < anchor.expiry_ms, E_EXPIRED);
        assert!(anchor.commitment == expected_commitment, E_WRONG_COMMITMENT);
        anchor.state = STATE_APPROVED;
        emit_transition(anchor, now);
    }

    public fun revoke(anchor: &mut BookingProofAnchor, clock: &Clock, ctx: &TxContext) {
        assert!(tx_context::sender(ctx) == anchor.principal, E_NOT_PRINCIPAL);
        assert!(anchor.state == STATE_ANCHORED || anchor.state == STATE_APPROVED, E_INVALID_STATE);
        anchor.state = STATE_REVOKED;
        emit_transition(anchor, clock.timestamp_ms());
    }

    /// The named agent may consume an approved authority exactly once.
    public fun consume(
        anchor: &mut BookingProofAnchor,
        replay_nonce: vector<u8>,
        clock: &Clock,
        ctx: &TxContext,
    ) {
        assert!(tx_context::sender(ctx) == anchor.named_agent, E_NOT_AGENT);
        assert!(anchor.state == STATE_APPROVED, E_INVALID_STATE);
        let now = clock.timestamp_ms();
        assert!(now < anchor.expiry_ms, E_EXPIRED);
        assert!(anchor.replay_nonce == replay_nonce, E_WRONG_NONCE);
        anchor.state = STATE_CONSUMED;
        emit_transition(anchor, now);
    }

    /// Attaches an opaque execution receipt reference; it is not fulfilment proof.
    public fun attach_execution_receipt(
        anchor: &mut BookingProofAnchor,
        receipt_reference: vector<u8>,
        clock: &Clock,
        ctx: &TxContext,
    ) {
        assert!(tx_context::sender(ctx) == anchor.named_agent, E_NOT_AGENT);
        assert!(anchor.state == STATE_CONSUMED, E_INVALID_STATE);
        assert!(receipt_reference.length() == 32, E_INVALID_DIGEST);
        anchor.receipt_reference = receipt_reference;
        anchor.state = STATE_RECEIPTED;
        emit_transition(anchor, clock.timestamp_ms());
    }

    fun emit_transition(anchor: &BookingProofAnchor, timestamp_ms: u64) {
        event::emit(AnchorTransition {
            anchor_id: object::id(anchor),
            schema_version: anchor.schema_version,
            state: anchor.state,
            timestamp_ms,
        });
    }

    public fun state(anchor: &BookingProofAnchor): u8 { anchor.state }
    public fun principal(anchor: &BookingProofAnchor): address { anchor.principal }
    public fun named_agent(anchor: &BookingProofAnchor): address { anchor.named_agent }
    public fun commitment(anchor: &BookingProofAnchor): &vector<u8> { &anchor.commitment }
    public fun receipt_reference(anchor: &BookingProofAnchor): &vector<u8> { &anchor.receipt_reference }
}
