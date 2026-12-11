/// Experiment: __NAME__. Replace this counter with the idea under test.
module __NAME__::__NAME__;

public struct Counter has key, store {
    id: UID,
    value: u64,
}

public fun create(ctx: &mut TxContext): Counter {
    Counter { id: object::new(ctx), value: 0 }
}

entry fun create_shared(ctx: &mut TxContext) {
    transfer::share_object(create(ctx));
}

public fun increment(counter: &mut Counter) {
    counter.value = counter.value + 1;
}

public fun value(counter: &Counter): u64 {
    counter.value
}

#[test_only]
public fun destroy_for_testing(counter: Counter) {
    let Counter { id, value: _ } = counter;
    id.delete();
}
