/// Admin Module for Prediction Game
///
/// Provides capability-based access control for privileged operations.
/// AdminCap is created once on publish and transferred to the deployer.
/// OracleCap is granted to the oracle agent address by the admin.
module prediction_game::admin {
    use sui::object::{Self, UID};
    use sui::tx_context::{Self, TxContext};
    use sui::transfer;

    // ==================== Error Codes ====================
    const E_NOT_ADMIN: u64 = 100;

    // ==================== Capabilities ====================

    /// Created once in init, transferred to deployer.
    /// Required for creating fixtures, granting oracle caps, and emergency actions.
    public struct AdminCap has key, store {
        id: UID,
    }

    /// Granted to the oracle agent address.
    /// Required for posting match results on-chain.
    public struct OracleCap has key, store {
        id: UID,
    }

    // ==================== Init ====================

    fun init(ctx: &mut TxContext) {
        transfer::transfer(
            AdminCap { id: object::new(ctx) },
            tx_context::sender(ctx),
        );
    }

    // ==================== Public Functions ====================

    /// Admin creates an OracleCap and transfers to the oracle agent address.
    public fun create_oracle_cap(
        _admin: &AdminCap,
        recipient: address,
        ctx: &mut TxContext,
    ) {
        transfer::transfer(
            OracleCap { id: object::new(ctx) },
            recipient,
        );
    }

    // ==================== Test Helpers ====================

    #[test_only]
    public fun create_test_admin_cap(ctx: &mut TxContext): AdminCap {
        AdminCap { id: object::new(ctx) }
    }

    #[test_only]
    public fun create_test_oracle_cap(ctx: &mut TxContext): OracleCap {
        OracleCap { id: object::new(ctx) }
    }

    #[test_only]
    public fun destroy_admin_cap(cap: AdminCap) {
        let AdminCap { id } = cap;
        object::delete(id);
    }

    #[test_only]
    public fun destroy_oracle_cap(cap: OracleCap) {
        let OracleCap { id } = cap;
        object::delete(id);
    }
}
