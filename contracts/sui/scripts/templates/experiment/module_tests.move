#[test_only]
module __NAME__::__NAME___tests;

use __NAME__::__NAME__;

#[test]
fun increment_counts_up() {
    let mut ctx = tx_context::dummy();
    let mut counter = __NAME__::create(&mut ctx);
    counter.increment();
    counter.increment();
    assert!(counter.value() == 2);
    counter.destroy_for_testing();
}
