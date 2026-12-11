/// Season Module for Prediction Game
///
/// Tracks seasons for organizing fixtures and leaderboards.
module prediction_game::season {
    use sui::object::{Self, UID, ID};
    use sui::tx_context::{Self, TxContext};
    use sui::transfer;
    use sui::event;
    use sui::clock::{Self, Clock};
    use std::string::String;

    use prediction_game::admin::AdminCap;

    // ==================== Error Codes ====================
    const E_SEASON_ENDED: u64 = 600;

    // ==================== Data Structures ====================

    /// A season grouping fixtures (e.g., "Rugby Championship 2026").
    public struct Season has key {
        id: UID,
        name: String,
        start_epoch_ms: u64,
        end_epoch_ms: u64,
        is_active: bool,
        fixture_count: u64,
        created_at: u64,
    }

    // ==================== Events ====================

    public struct SeasonCreated has copy, drop {
        season_id: ID,
        name: String,
        start_epoch_ms: u64,
        end_epoch_ms: u64,
    }

    // ==================== Public Functions ====================

    /// Admin creates a new season.
    public entry fun create_season(
        _admin: &AdminCap,
        name: String,
        start_epoch_ms: u64,
        end_epoch_ms: u64,
        clock: &Clock,
        ctx: &mut TxContext,
    ) {
        let season = Season {
            id: object::new(ctx),
            name,
            start_epoch_ms,
            end_epoch_ms,
            is_active: true,
            fixture_count: 0,
            created_at: clock::timestamp_ms(clock),
        };

        event::emit(SeasonCreated {
            season_id: object::id(&season),
            name: season.name,
            start_epoch_ms,
            end_epoch_ms,
        });

        transfer::share_object(season);
    }

    /// End a season. Admin only.
    public entry fun end_season(
        _admin: &AdminCap,
        season: &mut Season,
    ) {
        season.is_active = false;
    }

    /// Increment fixture count (called when fixture created for this season).
    public(package) fun increment_fixture_count(season: &mut Season) {
        season.fixture_count = season.fixture_count + 1;
    }

    // ==================== View Functions ====================

    public fun get_id(season: &Season): ID { object::id(season) }
    public fun get_name(season: &Season): String { season.name }
    public fun is_active(season: &Season): bool { season.is_active }
    public fun get_fixture_count(season: &Season): u64 { season.fixture_count }
}
