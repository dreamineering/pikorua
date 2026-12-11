/// Receipt Module for Prediction Game
///
/// Dynamic Display NFT receipts that update their visual when
/// prediction status changes (pending → won/lost).
/// Uses Sui Object Display standard for template-based rendering.
module prediction_game::receipt {
    use sui::object::{Self, UID, ID};
    use sui::tx_context::{Self, TxContext};
    use sui::transfer;
    use sui::event;
    use sui::package;
    use sui::display;
    use std::string::{Self, String};

    // ==================== Data Structures ====================

    /// One-time witness for Display creation.
    public struct RECEIPT has drop {}

    /// A prediction receipt NFT. Display template uses fields like
    /// {fixture_summary}, {status}, {outcome_picked} for dynamic rendering.
    public struct PredictionReceipt has key, store {
        id: UID,
        prediction_id: ID,
        fixture_summary: String,
        outcome_picked: String,
        stake_amount: u64,
        status: String,
        payout_amount: u64,
    }

    // ==================== Events ====================

    public struct ReceiptMinted has copy, drop {
        receipt_id: ID,
        prediction_id: ID,
        owner: address,
    }

    // ==================== Init (Display Template) ====================

    fun init(otw: RECEIPT, ctx: &mut TxContext) {
        let keys = vector[
            string::utf8(b"name"),
            string::utf8(b"description"),
            string::utf8(b"image_url"),
        ];

        let values = vector[
            string::utf8(b"Prediction: {fixture_summary}"),
            string::utf8(b"Picked {outcome_picked} | Stake: {stake_amount} MIST | {status}"),
            string::utf8(b"https://example.com/receipt/{status}.png"),
        ];

        let publisher = package::claim(otw, ctx);
        let mut display_obj = display::new_with_fields<PredictionReceipt>(
            &publisher,
            keys,
            values,
            ctx,
        );

        display::update_version(&mut display_obj);

        transfer::public_transfer(publisher, tx_context::sender(ctx));
        transfer::public_transfer(display_obj, tx_context::sender(ctx));
    }

    // ==================== Public Functions ====================

    /// Mint a receipt NFT for a prediction. Called after prediction is created.
    public fun mint_receipt(
        prediction_id: ID,
        fixture_summary: String,
        outcome_picked: String,
        stake_amount: u64,
        ctx: &mut TxContext,
    ): PredictionReceipt {
        let receipt = PredictionReceipt {
            id: object::new(ctx),
            prediction_id,
            fixture_summary,
            outcome_picked,
            stake_amount,
            status: string::utf8(b"pending"),
            payout_amount: 0,
        };

        event::emit(ReceiptMinted {
            receipt_id: object::id(&receipt),
            prediction_id,
            owner: tx_context::sender(ctx),
        });

        receipt
    }

    /// Update receipt status after settlement. Display auto-reflects change.
    public(package) fun update_status(
        receipt: &mut PredictionReceipt,
        status: String,
        payout_amount: u64,
    ) {
        receipt.status = status;
        receipt.payout_amount = payout_amount;
    }

    // ==================== View Functions ====================

    public fun get_prediction_id(receipt: &PredictionReceipt): ID { receipt.prediction_id }
    public fun get_status(receipt: &PredictionReceipt): String { receipt.status }
    public fun get_payout_amount(receipt: &PredictionReceipt): u64 { receipt.payout_amount }
}
