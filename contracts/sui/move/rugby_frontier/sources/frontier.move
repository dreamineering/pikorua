/// Rugby Frontier core Claim -> Craft -> Contest loop.
///
/// This package intentionally models only the first trust loop: owned player
/// state, shared resource sites, tool wear, soft-resource crafting, and
/// SUI-settled resource orders.
module rugby_frontier::frontier {
    use sui::clock::{Self, Clock};
    use sui::coin::{Self, Coin};
    use sui::event;
    use sui::sui::SUI;

    const E_NOT_OWNER: u64 = 0;
    const E_TOOL_WORN_OUT: u64 = 1;
    const E_ZERO_PRICE: u64 = 2;
    const E_ZERO_RECIPE: u64 = 3;
    const E_ALREADY_REFINED: u64 = 4;
    const E_NOT_REFINED: u64 = 5;
    const E_INCORRECT_PAYMENT: u64 = 6;

    const STARTER_TOOL_DURABILITY: u64 = 10;
    const STARTER_TOOL_TIER: u64 = 1;
    const REPAIR_BONUS_DURABILITY: u64 = 0;
    const UPGRADE_DURABILITY_STEP: u64 = 10;

    public struct Player has key, store {
        id: UID,
        owner: address,
        extraction_count: u64,
        level: u64,
    }

    public struct Site has key {
        id: UID,
        risk_tier: u64,
        raw_yield: u64,
        durability_cost: u64,
    }

    public struct Tool has key, store {
        id: UID,
        owner: address,
        tier: u64,
        durability: u64,
        max_durability: u64,
    }

    public struct ResourceBatch has key, store {
        id: UID,
        owner: address,
        resource_type: u64,
        amount: u64,
        refined: bool,
    }

    public struct MarketOrder has key {
        id: UID,
        seller: address,
        resource_type: u64,
        amount: u64,
        refined: bool,
        price_mist: u64,
    }

    #[allow(unused_field)]
    public struct PlayerOnboarded has copy, drop {
        player_id: ID,
        tool_id: ID,
        owner: address,
    }

    #[allow(unused_field)]
    public struct SiteCreated has copy, drop {
        site_id: ID,
        risk_tier: u64,
        raw_yield: u64,
        durability_cost: u64,
    }

    #[allow(unused_field)]
    public struct ResourceExtracted has copy, drop {
        player_id: ID,
        site_id: ID,
        tool_id: ID,
        resource_batch_id: ID,
        owner: address,
        amount: u64,
        tool_durability: u64,
        timestamp_ms: u64,
    }

    #[allow(unused_field)]
    public struct ResourceRefined has copy, drop {
        player_id: ID,
        raw_batch_id: ID,
        refined_batch_id: ID,
        owner: address,
        recipe_id: u64,
        amount: u64,
    }

    #[allow(unused_field)]
    public struct ToolRepaired has copy, drop {
        player_id: ID,
        tool_id: ID,
        owner: address,
        durability: u64,
    }

    #[allow(unused_field)]
    public struct ToolUpgraded has copy, drop {
        player_id: ID,
        tool_id: ID,
        owner: address,
        tier: u64,
        max_durability: u64,
    }

    #[allow(unused_field)]
    public struct MarketOrderListed has copy, drop {
        order_id: ID,
        seller: address,
        amount: u64,
        price_mist: u64,
    }

    #[allow(unused_field)]
    public struct MarketOrderFilled has copy, drop {
        order_id: ID,
        seller: address,
        buyer: address,
        amount: u64,
        price_mist: u64,
        timestamp_ms: u64,
    }

    #[allow(unused_field)]
    public struct MarketOrderCancelled has copy, drop {
        order_id: ID,
        seller: address,
        amount: u64,
    }

    #[allow(lint(public_entry))]
    public entry fun onboard(ctx: &mut TxContext) {
        let owner = tx_context::sender(ctx);
        let player = Player {
            id: object::new(ctx),
            owner,
            extraction_count: 0,
            level: 1,
        };
        let tool = Tool {
            id: object::new(ctx),
            owner,
            tier: STARTER_TOOL_TIER,
            durability: STARTER_TOOL_DURABILITY,
            max_durability: STARTER_TOOL_DURABILITY,
        };
        let player_id = object::id(&player);
        let tool_id = object::id(&tool);

        event::emit(PlayerOnboarded { player_id, tool_id, owner });
        transfer::public_transfer(player, owner);
        transfer::public_transfer(tool, owner);
    }

    #[test_only]
    public fun create_test_site(
        risk_tier: u64,
        raw_yield: u64,
        durability_cost: u64,
        ctx: &mut TxContext,
    ) {
        let site = Site {
            id: object::new(ctx),
            risk_tier,
            raw_yield,
            durability_cost,
        };
        let site_id = object::id(&site);

        event::emit(SiteCreated { site_id, risk_tier, raw_yield, durability_cost });
        transfer::share_object(site);
    }

    #[allow(lint(public_entry))]
    public entry fun extract(
        player: &mut Player,
        site: &Site,
        tool: &mut Tool,
        clock: &Clock,
        ctx: &mut TxContext,
    ) {
        let sender = tx_context::sender(ctx);
        assert_owner(player.owner, sender);
        assert_owner(tool.owner, sender);
        assert!(tool.durability >= site.durability_cost, E_TOOL_WORN_OUT);

        tool.durability = tool.durability - site.durability_cost;
        player.extraction_count = player.extraction_count + 1;

        let batch = ResourceBatch {
            id: object::new(ctx),
            owner: sender,
            resource_type: site.risk_tier,
            amount: site.raw_yield,
            refined: false,
        };
        let batch_id = object::id(&batch);

        event::emit(ResourceExtracted {
            player_id: object::id(player),
            site_id: object::id(site),
            tool_id: object::id(tool),
            resource_batch_id: batch_id,
            owner: sender,
            amount: site.raw_yield,
            tool_durability: tool.durability,
            timestamp_ms: clock::timestamp_ms(clock),
        });
        transfer::public_transfer(batch, sender);
    }

    #[allow(lint(public_entry))]
    public entry fun refine(
        player: &Player,
        raw_batch: ResourceBatch,
        recipe_id: u64,
        ctx: &mut TxContext,
    ) {
        let sender = tx_context::sender(ctx);
        assert_owner(player.owner, sender);
        assert_owner(raw_batch.owner, sender);
        assert!(recipe_id > 0, E_ZERO_RECIPE);
        assert!(!raw_batch.refined, E_ALREADY_REFINED);

        let ResourceBatch { id, owner: _, resource_type: _, amount, refined: _ } = raw_batch;
        let raw_batch_id = object::uid_to_inner(&id);
        object::delete(id);

        let refined_batch = ResourceBatch {
            id: object::new(ctx),
            owner: sender,
            resource_type: recipe_id,
            amount,
            refined: true,
        };
        let refined_batch_id = object::id(&refined_batch);

        event::emit(ResourceRefined {
            player_id: object::id(player),
            raw_batch_id,
            refined_batch_id,
            owner: sender,
            recipe_id,
            amount,
        });
        transfer::public_transfer(refined_batch, sender);
    }

    #[allow(lint(public_entry))]
    public entry fun repair(
        player: &Player,
        tool: &mut Tool,
        resource_batch: ResourceBatch,
        ctx: &mut TxContext,
    ) {
        let sender = tx_context::sender(ctx);
        assert_owner(player.owner, sender);
        assert_owner(tool.owner, sender);
        destroy_owned_batch(resource_batch, sender);

        tool.durability = tool.max_durability + REPAIR_BONUS_DURABILITY;
        event::emit(ToolRepaired {
            player_id: object::id(player),
            tool_id: object::id(tool),
            owner: sender,
            durability: tool.durability,
        });
    }

    #[allow(lint(public_entry))]
    public entry fun upgrade(
        player: &Player,
        tool: &mut Tool,
        resource_batch: ResourceBatch,
        ctx: &mut TxContext,
    ) {
        let sender = tx_context::sender(ctx);
        assert_owner(player.owner, sender);
        assert_owner(tool.owner, sender);
        assert_owner(resource_batch.owner, sender);
        assert!(resource_batch.refined, E_NOT_REFINED);
        destroy_batch(resource_batch);

        tool.tier = tool.tier + 1;
        tool.max_durability = tool.max_durability + UPGRADE_DURABILITY_STEP;
        tool.durability = tool.max_durability;
        event::emit(ToolUpgraded {
            player_id: object::id(player),
            tool_id: object::id(tool),
            owner: sender,
            tier: tool.tier,
            max_durability: tool.max_durability,
        });
    }

    #[allow(lint(public_entry))]
    public entry fun list_market_order(
        player: &Player,
        resource_batch: ResourceBatch,
        price_mist: u64,
        ctx: &mut TxContext,
    ) {
        let sender = tx_context::sender(ctx);
        assert_owner(player.owner, sender);
        assert_owner(resource_batch.owner, sender);
        assert!(price_mist > 0, E_ZERO_PRICE);

        let ResourceBatch { id, owner: _, resource_type, amount, refined } = resource_batch;
        object::delete(id);

        let order = MarketOrder {
            id: object::new(ctx),
            seller: sender,
            resource_type,
            amount,
            refined,
            price_mist,
        };
        let order_id = object::id(&order);

        event::emit(MarketOrderListed { order_id, seller: sender, amount, price_mist });
        transfer::share_object(order);
    }

    #[allow(lint(public_entry))]
    public entry fun fill_market_order(
        player: &Player,
        order: MarketOrder,
        payment: Coin<SUI>,
        clock: &Clock,
        ctx: &mut TxContext,
    ) {
        let buyer = tx_context::sender(ctx);
        assert_owner(player.owner, buyer);
        assert!(coin::value(&payment) == order.price_mist, E_INCORRECT_PAYMENT);

        let MarketOrder { id, seller, resource_type, amount, refined, price_mist } = order;
        let order_id = object::uid_to_inner(&id);
        object::delete(id);

        transfer::public_transfer(payment, seller);

        let batch = ResourceBatch {
            id: object::new(ctx),
            owner: buyer,
            resource_type,
            amount,
            refined,
        };

        event::emit(MarketOrderFilled {
            order_id,
            seller,
            buyer,
            amount,
            price_mist,
            timestamp_ms: clock::timestamp_ms(clock),
        });
        transfer::public_transfer(batch, buyer);
    }

    #[allow(lint(public_entry))]
    public entry fun cancel_market_order(
        player: &Player,
        order: MarketOrder,
        ctx: &mut TxContext,
    ) {
        let sender = tx_context::sender(ctx);
        assert_owner(player.owner, sender);
        assert_owner(order.seller, sender);

        let MarketOrder { id, seller, resource_type, amount, refined, price_mist: _ } = order;
        let order_id = object::uid_to_inner(&id);
        object::delete(id);

        let batch = ResourceBatch {
            id: object::new(ctx),
            owner: sender,
            resource_type,
            amount,
            refined,
        };

        event::emit(MarketOrderCancelled { order_id, seller, amount });
        transfer::public_transfer(batch, sender);
    }

    public fun player_owner(player: &Player): address { player.owner }
    public fun tool_owner(tool: &Tool): address { tool.owner }
    public fun tool_tier(tool: &Tool): u64 { tool.tier }
    public fun tool_durability(tool: &Tool): u64 { tool.durability }
    public fun tool_max_durability(tool: &Tool): u64 { tool.max_durability }
    public fun resource_owner(batch: &ResourceBatch): address { batch.owner }
    public fun resource_amount(batch: &ResourceBatch): u64 { batch.amount }
    public fun resource_refined(batch: &ResourceBatch): bool { batch.refined }
    public fun market_order_price(order: &MarketOrder): u64 { order.price_mist }

    fun assert_owner(owner: address, sender: address) {
        assert!(owner == sender, E_NOT_OWNER);
    }

    fun destroy_owned_batch(batch: ResourceBatch, expected_owner: address) {
        assert_owner(batch.owner, expected_owner);
        destroy_batch(batch);
    }

    fun destroy_batch(batch: ResourceBatch) {
        let ResourceBatch { id, owner: _, resource_type: _, amount: _, refined: _ } = batch;
        object::delete(id);
    }
}
