module depin_core::protocol {
    use sui::object::{Self, UID, ID};
    use sui::tx_context::{Self, TxContext};
    use sui::transfer;
    use sui::event;
    use sui::table::{Self, Table};
    use sui::clock::{Self, Clock};
    use std::string::{Self, String};

    /// Error codes
    const E_NOT_AUTHORIZED: u64 = 1;
    const E_INVALID_PARAMETERS: u64 = 2;
    const E_PROTOCOL_PAUSED: u64 = 3;
    const E_DEVICE_ALREADY_EXISTS: u64 = 4;

    /// Core protocol configuration
    struct ProtocolConfig has key, store {
        id: UID,
        version: u64,
        admin: address,
        paused: bool,
        min_stake: u64,
        reward_rate: u64,
        slash_rate: u64,
        data_validity_period: u64,
        created_at: u64,
        updated_at: u64,
    }

    /// Protocol statistics
    struct ProtocolStats has key, store {
        id: UID,
        total_devices: u64,
        active_devices: u64,
        total_data_points: u64,
        total_rewards_distributed: u64,
        total_slashed: u64,
    }

    /// Events
    struct ProtocolInitialized has copy, drop {
        config_id: ID,
        admin: address,
        timestamp: u64,
    }

    struct ProtocolUpdated has copy, drop {
        config_id: ID,
        version: u64,
        timestamp: u64,
    }

    struct ProtocolPaused has copy, drop {
        config_id: ID,
        timestamp: u64,
    }

    struct ProtocolResumed has copy, drop {
        config_id: ID,
        timestamp: u64,
    }

    /// Initialize the DePIN protocol
    public fun initialize(
        min_stake: u64,
        reward_rate: u64,
        slash_rate: u64,
        data_validity_period: u64,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let sender = tx_context::sender(ctx);
        let now = clock::timestamp_ms(clock);

        let config = ProtocolConfig {
            id: object::new(ctx),
            version: 1,
            admin: sender,
            paused: false,
            min_stake,
            reward_rate,
            slash_rate,
            data_validity_period,
            created_at: now,
            updated_at: now,
        };

        let stats = ProtocolStats {
            id: object::new(ctx),
            total_devices: 0,
            active_devices: 0,
            total_data_points: 0,
            total_rewards_distributed: 0,
            total_slashed: 0,
        };

        let config_id = object::id(&config);

        event::emit(ProtocolInitialized {
            config_id,
            admin: sender,
            timestamp: now,
        });

        transfer::share_object(config);
        transfer::share_object(stats);
    }

    /// Update protocol configuration
    public fun update_config(
        config: &mut ProtocolConfig,
        min_stake: u64,
        reward_rate: u64,
        slash_rate: u64,
        data_validity_period: u64,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        assert!(tx_context::sender(ctx) == config.admin, E_NOT_AUTHORIZED);
        assert!(!config.paused, E_PROTOCOL_PAUSED);

        config.min_stake = min_stake;
        config.reward_rate = reward_rate;
        config.slash_rate = slash_rate;
        config.data_validity_period = data_validity_period;
        config.version = config.version + 1;
        config.updated_at = clock::timestamp_ms(clock);

        event::emit(ProtocolUpdated {
            config_id: object::id(config),
            version: config.version,
            timestamp: config.updated_at,
        });
    }

    /// Pause the protocol
    public fun pause(
        config: &mut ProtocolConfig,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        assert!(tx_context::sender(ctx) == config.admin, E_NOT_AUTHORIZED);
        assert!(!config.paused, E_PROTOCOL_PAUSED);

        config.paused = true;
        config.updated_at = clock::timestamp_ms(clock);

        event::emit(ProtocolPaused {
            config_id: object::id(config),
            timestamp: config.updated_at,
        });
    }

    /// Resume the protocol
    public fun resume(
        config: &mut ProtocolConfig,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        assert!(tx_context::sender(ctx) == config.admin, E_NOT_AUTHORIZED);
        assert!(config.paused, E_INVALID_PARAMETERS);

        config.paused = false;
        config.updated_at = clock::timestamp_ms(clock);

        event::emit(ProtocolResumed {
            config_id: object::id(config),
            timestamp: config.updated_at,
        });
    }

    /// Transfer admin rights
    public fun transfer_admin(
        config: &mut ProtocolConfig,
        new_admin: address,
        ctx: &mut TxContext
    ) {
        assert!(tx_context::sender(ctx) == config.admin, E_NOT_AUTHORIZED);
        config.admin = new_admin;
    }

    /// Update protocol statistics
    public fun increment_device_count(stats: &mut ProtocolStats) {
        stats.total_devices = stats.total_devices + 1;
        stats.active_devices = stats.active_devices + 1;
    }

    public fun decrement_active_devices(stats: &mut ProtocolStats) {
        if (stats.active_devices > 0) {
            stats.active_devices = stats.active_devices - 1;
        };
    }

    public fun add_data_point(stats: &mut ProtocolStats) {
        stats.total_data_points = stats.total_data_points + 1;
    }

    public fun add_rewards(stats: &mut ProtocolStats, amount: u64) {
        stats.total_rewards_distributed = stats.total_rewards_distributed + amount;
    }

    public fun add_slashed(stats: &mut ProtocolStats, amount: u64) {
        stats.total_slashed = stats.total_slashed + amount;
    }

    /// Getters
    public fun is_paused(config: &ProtocolConfig): bool {
        config.paused
    }

    public fun get_min_stake(config: &ProtocolConfig): u64 {
        config.min_stake
    }

    public fun get_reward_rate(config: &ProtocolConfig): u64 {
        config.reward_rate
    }

    public fun get_slash_rate(config: &ProtocolConfig): u64 {
        config.slash_rate
    }

    public fun get_data_validity_period(config: &ProtocolConfig): u64 {
        config.data_validity_period
    }

    public fun get_admin(config: &ProtocolConfig): address {
        config.admin
    }

    public fun get_total_devices(stats: &ProtocolStats): u64 {
        stats.total_devices
    }

    public fun get_active_devices(stats: &ProtocolStats): u64 {
        stats.active_devices
    }

    public fun get_total_data_points(stats: &ProtocolStats): u64 {
        stats.total_data_points
    }
}