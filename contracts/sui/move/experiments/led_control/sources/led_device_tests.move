#[test_only]
module experiments::led_device_tests {
    use sui::test_scenario::{Self, Scenario};
    use sui::clock::{Self, Clock};
    use experiments::led_device::{Self, LEDDevice, LEDCommand};

    #[test]
    fun test_create_led_device() {
        let scenario = test_scenario::begin(@0x1);
        let clock = test_scenario::next_tx_context(&mut scenario);
        
        // Create a clock object for testing
        let clock_obj = clock::create_for_testing(&clock);
        
        // Create LED device
        led_device::create_led_device(
            string::utf8(b"Test LED"),
            &clock_obj,
            &mut clock
        );
        
        test_scenario::next_tx_context(&mut scenario);
        test_scenario::end(scenario);
    }

    #[test]
    fun test_toggle_led() {
        let scenario = test_scenario::begin(@0x1);
        let clock = test_scenario::next_tx_context(&mut scenario);
        
        // Create a clock object for testing
        let clock_obj = clock::create_for_testing(&clock);
        
        // Create LED device
        led_device::create_led_device(
            string::utf8(b"Test LED"),
            &clock_obj,
            &mut clock
        );
        
        test_scenario::next_tx_context(&mut scenario);
        
        // Toggle LED
        let device = test_scenario::take_immutable<LEDDevice>(&scenario);
        led_device::toggle_led(&mut device, &clock_obj, &mut clock);
        test_scenario::return_immutable(device);
        
        test_scenario::end(scenario);
    }

    #[test]
    fun test_set_brightness() {
        let scenario = test_scenario::begin(@0x1);
        let clock = test_scenario::next_tx_context(&mut scenario);
        
        // Create a clock object for testing
        let clock_obj = clock::create_for_testing(&clock);
        
        // Create LED device
        led_device::create_led_device(
            string::utf8(b"Test LED"),
            &clock_obj,
            &mut clock
        );
        
        test_scenario::next_tx_context(&mut scenario);
        
        // Set brightness to 50%
        let device = test_scenario::take_immutable<LEDDevice>(&scenario);
        led_device::set_brightness(&mut device, 128, &clock_obj, &mut clock);
        test_scenario::return_immutable(device);
        
        test_scenario::end(scenario);
    }

    #[test]
    fun test_set_color() {
        let scenario = test_scenario::begin(@0x1);
        let clock = test_scenario::next_tx_context(&mut scenario);
        
        // Create a clock object for testing
        let clock_obj = clock::create_for_testing(&clock);
        
        // Create LED device
        led_device::create_led_device(
            string::utf8(b"Test LED"),
            &clock_obj,
            &mut clock
        );
        
        test_scenario::next_tx_context(&mut scenario);
        
        // Set color to red
        let device = test_scenario::take_immutable<LEDDevice>(&scenario);
        led_device::set_color(&mut device, 0xFF0000, &clock_obj, &mut clock);
        test_scenario::return_immutable(device);
        
        test_scenario::end(scenario);
    }

    #[test]
    fun test_execute_command() {
        let scenario = test_scenario::begin(@0x1);
        let clock = test_scenario::next_tx_context(&mut scenario);
        
        // Create a clock object for testing
        let clock_obj = clock::create_for_testing(&clock);
        
        // Create LED device
        led_device::create_led_device(
            string::utf8(b"Test LED"),
            &clock_obj,
            &mut clock
        );
        
        test_scenario::next_tx_context(&mut scenario);
        
        // Execute a complex command
        let device = test_scenario::take_immutable<LEDDevice>(&scenario);
        let command = led_device::create_command(2, 255, 0x00FF00, 5000); // Toggle with green color
        led_device::execute_command(&mut device, command, &clock_obj, &mut clock);
        test_scenario::return_immutable(device);
        
        test_scenario::end(scenario);
    }
}
