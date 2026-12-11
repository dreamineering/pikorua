module cross_chain_bridge::bridge_protocol {
    use sui::object::{Self, UID, ID};
    use sui::tx_context::{Self, TxContext};
    use sui::transfer;
    use sui::event;
    use sui::clock::{Self, Clock};
    use sui::table::{Self, Table};
    use std::string::{Self, String};
    use std::vector;

    /// Error codes
    const E_NOT_BRIDGE_OPERATOR: u64 = 400;
    const E_INSUFFICIENT_LIQUIDITY: u64 = 401;
    const E_INVALID_CROSS_CHAIN_TX: u64 = 402;
    const E_BRIDGE_PAUSED: u64 = 403;
    const E_INVALID_PROOF: u64 = 404;

    /// Bridge configuration for cross-chain operations
    struct BridgeConfig has key, store {
        id: UID,
        operator: address,
        target_chain: String, // "solana", "ethereum", etc.
        bridge_address: String, // Target chain bridge address
        min_liquidity: u64,
        max_transaction_size: u64,
        bridge_fee_rate: u64, // basis points (1 = 0.01%)
        validator_set: vector<address>,
        required_signatures: u64,
        is_active: bool,
        total_volume: u64,
        total_fees_collected: u64,
        created_at: u64,
        last_updated: u64,
    }

    /// Cross-chain transaction representation
    struct CrossChainTransaction has key, store {
        id: UID,
        bridge_id: ID,
        sender: address,
        recipient: String, // Target chain address
        amount: u64,
        asset_type: AssetType,
        source_chain: String,
        target_chain: String,
        status: TransactionStatus,
        proof_hash: vector<u8>,
        merkle_root: vector<u8>,
        created_at: u64,
        completed_at: u64,
        fee_amount: u64,
    }

    /// Asset types that can be bridged
    struct AssetType has store, copy, drop {
        native_token: bool,
        nft: bool,
        depin_rewards: bool,
        insurance_claim: bool,
        yield_tokens: bool,
        governance_tokens: bool,
    }

    /// Transaction status tracking
    struct TransactionStatus has store, copy, drop {
        pending: bool,
        confirmed: bool,
        completed: bool,
        failed: bool,
        disputed: bool,
    }

    /// Liquidity pool for bridge operations
    struct BridgeLiquidityPool has key, store {
        id: UID,
        bridge_id: ID,
        asset_type: AssetType,
        total_liquidity: u64,
        available_liquidity: u64,
        locked_liquidity: u64,
        liquidity_providers: vector<address>,
        provider_shares: Table<address, u64>,
        total_shares: u64,
        created_at: u64,
        last_updated: u64,
    }

    /// Validator set for bridge consensus
    struct BridgeValidator has key, store {
        id: UID,
        bridge_id: ID,
        validator_address: address,
        stake_amount: u64,
        is_active: bool,
        total_validations: u64,
        successful_validations: u64,
        reputation_score: u64,
        last_validation: u64,
        created_at: u64,
    }

    /// Merkle proof for cross-chain verification
    struct MerkleProof has key, store {
        id: UID,
        transaction_id: ID,
        proof_path: vector<vector<u8>>,
        leaf_index: u64,
        tree_depth: u64,
        root_hash: vector<u8>,
        verified: bool,
        created_at: u64,
    }

    /// DePIN asset tokenization (inspired by DeVin Labs)
    struct DepinAssetToken has key, store {
        id: UID,
        original_asset_id: ID, // SUI object ID
        tokenized_on: String,  // Target chain
        token_address: String, // Target chain token address
        asset_type: String,    // "sensor", "farm", "zone", etc.
        metadata_uri: String,  // IPFS hash
        total_supply: u64,
        circulating_supply: u64,
        bridge_fee_paid: u64,
        created_at: u64,
    }

    /// Insurance claim bridge (inspired by Baxus)
    struct InsuranceClaimBridge has key, store {
        id: UID,
        original_claim_id: ID,
        target_chain: String,
        claim_amount: u64,
        asset_type: String,
        proof_of_loss: vector<u8>,
        claim_status: String,
        bridge_fee: u64,
        created_at: u64,
    }

    /// Events
    struct BridgeInitialized has copy, drop {
        bridge_id: ID,
        operator: address,
        target_chain: String,
        timestamp: u64,
    }

    struct CrossChainTransactionInitiated has copy, drop {
        transaction_id: ID,
        bridge_id: ID,
        sender: address,
        amount: u64,
        target_chain: String,
        timestamp: u64,
    }

    struct CrossChainTransactionCompleted has copy, drop {
        transaction_id: ID,
        bridge_id: ID,
        proof_hash: vector<u8>,
        timestamp: u64,
    }

    struct LiquidityAdded has copy, drop {
        pool_id: ID,
        provider: address,
        amount: u64,
        shares_minted: u64,
        timestamp: u64,
    }

    struct DepinAssetTokenized has copy, drop {
        token_id: ID,
        original_asset_id: ID,
        target_chain: String,
        total_supply: u64,
        timestamp: u64,
    }

    /// Initialize a new bridge
    public fun initialize_bridge(
        target_chain: String,
        bridge_address: String,
        min_liquidity: u64,
        max_transaction_size: u64,
        bridge_fee_rate: u64,
        validator_set: vector<address>,
        required_signatures: u64,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let sender = tx_context::sender(ctx);
        let now = clock::timestamp_ms(clock);

        let bridge = BridgeConfig {
            id: object::new(ctx),
            operator: sender,
            target_chain,
            bridge_address,
            min_liquidity,
            max_transaction_size,
            bridge_fee_rate,
            validator_set,
            required_signatures,
            is_active: true,
            total_volume: 0,
            total_fees_collected: 0,
            created_at: now,
            last_updated: now,
        };

        let bridge_id = object::id(&bridge);

        event::emit(BridgeInitialized {
            bridge_id,
            operator: sender,
            target_chain,
            timestamp: now,
        });

        transfer::share_object(bridge);
    }

    /// Initiate a cross-chain transaction
    public fun initiate_cross_chain_transaction(
        bridge: &mut BridgeConfig,
        recipient: String,
        amount: u64,
        asset_type: AssetType,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        assert!(bridge.is_active, E_BRIDGE_PAUSED);
        assert!(amount <= bridge.max_transaction_size, E_INVALID_CROSS_CHAIN_TX);
        assert!(amount > 0, E_INVALID_CROSS_CHAIN_TX);

        let sender = tx_context::sender(ctx);
        let now = clock::timestamp_ms(clock);

        // Calculate bridge fee
        let fee_amount = (amount * bridge.bridge_fee_rate) / 10000;

        let transaction = CrossChainTransaction {
            id: object::new(ctx),
            bridge_id: object::id(bridge),
            sender,
            recipient,
            amount,
            asset_type,
            source_chain: string::utf8(b"SUI"),
            target_chain: bridge.target_chain,
            status: TransactionStatus {
                pending: true,
                confirmed: false,
                completed: false,
                failed: false,
                disputed: false,
            },
            proof_hash: vector::empty(),
            merkle_root: vector::empty(),
            created_at: now,
            completed_at: 0,
            fee_amount,
        };

        bridge.total_volume = bridge.total_volume + amount;
        bridge.total_fees_collected = bridge.total_fees_collected + fee_amount;
        bridge.last_updated = now;

        let transaction_id = object::id(&transaction);

        event::emit(CrossChainTransactionInitiated {
            transaction_id,
            bridge_id: object::id(bridge),
            sender,
            amount,
            target_chain: bridge.target_chain,
            timestamp: now,
        });

        transfer::share_object(transaction);
    }

    /// Complete a cross-chain transaction with proof
    public fun complete_cross_chain_transaction(
        transaction: &mut CrossChainTransaction,
        proof_hash: vector<u8>,
        merkle_root: vector<u8>,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        assert!(transaction.status.pending, E_INVALID_CROSS_CHAIN_TX);

        let now = clock::timestamp_ms(clock);

        transaction.status.pending = false;
        transaction.status.confirmed = true;
        transaction.status.completed = true;
        transaction.proof_hash = proof_hash;
        transaction.merkle_root = merkle_root;
        transaction.completed_at = now;

        event::emit(CrossChainTransactionCompleted {
            transaction_id: object::id(transaction),
            bridge_id: transaction.bridge_id,
            proof_hash,
            timestamp: now,
        });
    }

    /// Create liquidity pool for bridge
    public fun create_liquidity_pool(
        bridge: &BridgeConfig,
        asset_type: AssetType,
        initial_liquidity: u64,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let sender = tx_context::sender(ctx);
        let now = clock::timestamp_ms(clock);

        let pool = BridgeLiquidityPool {
            id: object::new(ctx),
            bridge_id: object::id(bridge),
            asset_type,
            total_liquidity: initial_liquidity,
            available_liquidity: initial_liquidity,
            locked_liquidity: 0,
            liquidity_providers: vector::singleton(sender),
            provider_shares: table::new(ctx),
            total_shares: initial_liquidity,
            created_at: now,
            last_updated: now,
        };

        // Add initial provider
        table::add(&mut pool.provider_shares, sender, initial_liquidity);

        transfer::share_object(pool);
    }

    /// Add liquidity to bridge pool
    public fun add_liquidity(
        pool: &mut BridgeLiquidityPool,
        amount: u64,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let sender = tx_context::sender(ctx);
        let now = clock::timestamp_ms(clock);

        pool.total_liquidity = pool.total_liquidity + amount;
        pool.available_liquidity = pool.available_liquidity + amount;

        // Calculate shares to mint
        let shares_to_mint = if (pool.total_shares == 0) {
            amount
        } else {
            (amount * pool.total_shares) / pool.total_liquidity
        };

        pool.total_shares = pool.total_shares + shares_to_mint;

        // Add provider if new
        let provider_exists = false;
        let i = 0;
        while (i < vector::length(&pool.liquidity_providers)) {
            if (*vector::borrow(&pool.liquidity_providers, i) == sender) {
                provider_exists = true;
                break;
            };
            i = i + 1;
        };

        if (!provider_exists) {
            vector::push_back(&mut pool.liquidity_providers, sender);
        };

        // Update provider shares
        if (table::contains(&pool.provider_shares, sender)) {
            let existing = table::borrow_mut(&mut pool.provider_shares, sender);
            *existing = *existing + shares_to_mint;
        } else {
            table::add(&mut pool.provider_shares, sender, shares_to_mint);
        };

        pool.last_updated = now;

        event::emit(LiquidityAdded {
            pool_id: object::id(pool),
            provider: sender,
            amount,
            shares_minted: shares_to_mint,
            timestamp: now,
        });
    }

    /// Tokenize DePIN asset for cross-chain use (DeVin Labs inspired)
    public fun tokenize_depin_asset(
        bridge: &BridgeConfig,
        original_asset_id: ID,
        target_chain: String,
        token_address: String,
        asset_type: String,
        metadata_uri: String,
        total_supply: u64,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let sender = tx_context::sender(ctx);
        let now = clock::timestamp_ms(clock);

        // Calculate bridge fee
        let bridge_fee = (total_supply * bridge.bridge_fee_rate) / 10000;

        let token = DepinAssetToken {
            id: object::new(ctx),
            original_asset_id,
            tokenized_on: target_chain,
            token_address,
            asset_type,
            metadata_uri,
            total_supply,
            circulating_supply: 0,
            bridge_fee_paid: bridge_fee,
            created_at: now,
        };

        let token_id = object::id(&token);

        event::emit(DepinAssetTokenized {
            token_id,
            original_asset_id,
            target_chain,
            total_supply,
            timestamp: now,
        });

        transfer::share_object(token);
    }

    /// Bridge insurance claim (Baxus inspired)
    public fun bridge_insurance_claim(
        bridge: &BridgeConfig,
        original_claim_id: ID,
        target_chain: String,
        claim_amount: u64,
        asset_type: String,
        proof_of_loss: vector<u8>,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let sender = tx_context::sender(ctx);
        let now = clock::timestamp_ms(clock);

        // Calculate bridge fee
        let bridge_fee = (claim_amount * bridge.bridge_fee_rate) / 10000;

        let claim = InsuranceClaimBridge {
            id: object::new(ctx),
            original_claim_id,
            target_chain,
            claim_amount,
            asset_type,
            proof_of_loss,
            claim_status: string::utf8(b"pending"),
            bridge_fee,
            created_at: now,
        };

        transfer::share_object(claim);
    }

    /// Add validator to bridge
    public fun add_validator(
        bridge: &BridgeConfig,
        validator_address: address,
        stake_amount: u64,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let sender = tx_context::sender(ctx);
        let now = clock::timestamp_ms(clock);

        let validator = BridgeValidator {
            id: object::new(ctx),
            bridge_id: object::id(bridge),
            validator_address,
            stake_amount,
            is_active: true,
            total_validations: 0,
            successful_validations: 0,
            reputation_score: 100, // default perfect score
            last_validation: 0,
            created_at: now,
        };

        transfer::share_object(validator);
    }

    /// Create merkle proof for transaction verification
    public fun create_merkle_proof(
        transaction: &CrossChainTransaction,
        proof_path: vector<vector<u8>>,
        leaf_index: u64,
        tree_depth: u64,
        root_hash: vector<u8>,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let now = clock::timestamp_ms(clock);

        let proof = MerkleProof {
            id: object::new(ctx),
            transaction_id: object::id(transaction),
            proof_path,
            leaf_index,
            tree_depth,
            root_hash,
            verified: false,
            created_at: now,
        };

        transfer::share_object(proof);
    }

    /// Verify merkle proof
    public fun verify_merkle_proof(
        proof: &mut MerkleProof,
        expected_root: vector<u8>
    ): bool {
        // In production, this would implement actual merkle tree verification
        let is_valid = proof.root_hash == expected_root;
        proof.verified = is_valid;
        is_valid
    }

    /// Get bridge statistics
    public fun get_bridge_stats(bridge: &BridgeConfig): (u64, u64, u64) {
        (bridge.total_volume, bridge.total_fees_collected, bridge.last_updated)
    }

    /// Pause bridge operations
    public fun pause_bridge(
        bridge: &mut BridgeConfig,
        ctx: &mut TxContext
    ) {
        assert!(tx_context::sender(ctx) == bridge.operator, E_NOT_BRIDGE_OPERATOR);
        bridge.is_active = false;
    }

    /// Resume bridge operations
    public fun resume_bridge(
        bridge: &mut BridgeConfig,
        ctx: &mut TxContext
    ) {
        assert!(tx_context::sender(ctx) == bridge.operator, E_NOT_BRIDGE_OPERATOR);
        bridge.is_active = true;
    }
}
