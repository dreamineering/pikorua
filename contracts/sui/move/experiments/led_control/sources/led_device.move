module experiments::led_device {
    use sui::object::{Self, UID, ID};
    use sui::tx_context::{Self, TxContext};
    use sui::transfer;
    use sui::event;
    use sui::clock::{Self, Clock};

    /// Error codes
    const E_NOT_DEVICE_agent: u64 = 500;
    const E_DEVICE_OFFLINE: u64 = 501;
    const E_INVALID_COMMAND: u64 = 502;

    /// LED Device object - represents a physical LED connected to blockchain
    struct LEDDevice has key, store {
        id: UID,
        agent: address,
        device_name: String,
        is_on: bool,
        brightness: u8,        // 0-255 brightness level
        color: u32,           // RGB color value
        total_toggles: u64,   // Number of times LED has been toggled
        last_toggled: u64,    // Timestamp of last toggle
        created_at: u64,
        metadata: vector<u8>, // Additional device metadata
    }

    /// LED Command - represents a command sent to the LED
    struct LEDCommand has store, copy, drop {
        command_type: u8,     // 0=off, 1=on, 2=toggle, 3=set_brightness, 4=set_color
        brightness: u8,       // Brightness level (0-255)
        color: u32,          // RGB color value
        duration: u64,       // Duration in milliseconds (0 = indefinite)
    }

    /// Events
    struct LEDDeviceCreated has copy, drop {
        device_id: ID,
        agent: address,
        device_name: String,
        timestamp: u64,
    }

    struct LEDToggled has copy, drop {
        device_id: ID,
        is_on: bool,
        brightness: u8,
        color: u32,
        timestamp: u64,
    }

    struct LEDCommandExecuted has copy, drop {
        device_id: ID,
        command_type: u8,
        brightness: u8,
        color: u32,
        duration: u64,
        timestamp: u64,
    }

    /// Create a new LED device
    public fun create_led_device(
        device_name: String,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let sender = tx_context::sender(ctx);
        let now = clock::timestamp_ms(clock);

        let device = LEDDevice {
            id: object::new(ctx),
            agent: sender,
            device_name,
            is_on: false,
            brightness: 255, // Default full brightness
            color: 0xFFFFFF, // Default white
            total_toggles: 0,
            last_toggled: 0,
            created_at: now,
            metadata: vector::empty(),
        };

        let device_id = object::id(&device);

        event::emit(LEDDeviceCreated {
            device_id,
            agent: sender,
            device_name,
            timestamp: now,
        });

        transfer::share_object(device);
    }

    /// Toggle LED on/off
    public fun toggle_led(
        device: &mut LEDDevice,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        assert!(tx_context::sender(ctx) == device.owner, E_NOT_DEVICE_OWNER);

        let now = clock::timestamp_ms(clock);
        device.is_on = !device.is_on;
        device.total_toggles = device.total_toggles + 1;
        device.last_toggled = now;

        event::emit(LEDToggled {
            device_id: object::id(device),
            is_on: device.is_on,
            brightness: device.brightness,
            color: device.color,
            timestamp: now,
        });
    }

    /// Turn LED on
    public fun turn_on(
        device: &mut LEDDevice,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        assert!(tx_context::sender(ctx) == device.owner, E_NOT_DEVICE_OWNER);

        if (!device.is_on) {
            let now = clock::timestamp_ms(clock);
            device.is_on = true;
            device.total_toggles = device.total_toggles + 1;
            device.last_toggled = now;

            event::emit(LEDToggled {
                device_id: object::id(device),
                is_on: device.is_on,
                brightness: device.brightness,
                color: device.color,
                timestamp: now,
            });
        };
    }

    /// Turn LED off
    public fun turn_off(
        device: &mut LEDDevice,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        assert!(tx_context::sender(ctx) == device.owner, E_NOT_DEVICE_OWNER);

        if (device.is_on) {
            let now = clock::timestamp_ms(clock);
            device.is_on = false;
            device.total_toggles = device.total_toggles + 1;
            device.last_toggled = now;

            event::emit(LEDToggled {
                device_id: object::id(device),
                is_on: device.is_on,
                brightness: device.brightness,
                color: device.color,
                timestamp: now,
            });
        };
    }

    /// Set LED brightness
    public fun set_brightness(
        device: &mut LEDDevice,
        brightness: u8,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        assert!(tx_context::sender(ctx) == device.owner, E_NOT_DEVICE_OWNER);
        assert!(brightness <= 255, E_INVALID_COMMAND);

        let now = clock::timestamp_ms(clock);
        device.brightness = brightness;

        event::emit(LEDCommandExecuted {
            device_id: object::id(device),
            command_type: 3, // set_brightness
            brightness,
            color: device.color,
            duration: 0,
            timestamp: now,
        });
    }

    /// Set LED color
    public fun set_color(
        device: &mut LEDDevice,
        color: u32,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        assert!(tx_context::sender(ctx) == device.owner, E_NOT_DEVICE_OWNER);

        let now = clock::timestamp_ms(clock);
        device.color = color;

        event::emit(LEDCommandExecuted {
            device_id: object::id(device),
            command_type: 4, // set_color
            brightness: device.brightness,
            color,
            duration: 0,
            timestamp: now,
        });
    }

    /// Execute a complex LED command
    public fun execute_command(
        device: &mut LEDDevice,
        command: LEDCommand,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        assert!(tx_context::sender(ctx) == device.owner, E_NOT_DEVICE_OWNER);

        let now = clock::timestamp_ms(clock);

        // Execute command based on type
        if (command.command_type == 0) {
            // Turn off
            device.is_on = false;
        } else if (command.command_type == 1) {
            // Turn on
            device.is_on = true;
        } else if (command.command_type == 2) {
            // Toggle
            device.is_on = !device.is_on;
        } else if (command.command_type == 3) {
            // Set brightness
            device.brightness = command.brightness;
        } else if (command.command_type == 4) {
            // Set color
            device.color = command.color;
        } else {
            abort E_INVALID_COMMAND;
        };

        // Update toggle count if state changed
        if (command.command_type <= 2) {
            device.total_toggles = device.total_toggles + 1;
            device.last_toggled = now;
        };

        event::emit(LEDCommandExecuted {
            device_id: object::id(device),
            command_type: command.command_type,
            brightness: command.brightness,
            color: command.color,
            duration: command.duration,
            timestamp: now,
        });
    }

    /// Get LED device status
    public fun get_device_status(device: &LEDDevice): (bool, u8, u32, u64) {
        (device.is_on, device.brightness, device.color, device.total_toggles)
    }

    /// Update device metadata
    public fun update_metadata(
        device: &mut LEDDevice,
        metadata: vector<u8>,
        ctx: &mut TxContext
    ) {
        assert!(tx_context::sender(ctx) == device.owner, E_NOT_DEVICE_OWNER);
        device.metadata = metadata;
    }

    /// Transfer device ownership
    public fun transfer_ownership(
        device: &mut LEDDevice,
        new_agent: address,
        ctx: &mut TxContext
    ) {
        assert!(tx_context::sender(ctx) == device.owner, E_NOT_DEVICE_OWNER);
        device.owner = new_owner;
    }

    /// Create a simple LED command
    public fun create_command(
        command_type: u8,
        brightness: u8,
        color: u32,
        duration: u64
    ): LEDCommand {
        LEDCommand {
            command_type,
            brightness,
            color,
            duration,
        }
    }

    /// Create toggle command
    public fun create_toggle_command(): LEDCommand {
        create_command(2, 255, 0xFFFFFF, 0)
    }

    /// Create turn on command
    public fun create_turn_on_command(): LEDCommand {
        create_command(1, 255, 0xFFFFFF, 0)
    }

    /// Create turn off command
    public fun create_turn_off_command(): LEDCommand {
        create_command(0, 0, 0x000000, 0)
    }

    /// Create set brightness command
    public fun create_brightness_command(brightness: u8): LEDCommand {
        create_command(3, brightness, 0xFFFFFF, 0)
    }

    /// Create set color command
    public fun create_color_command(color: u32): LEDCommand {
        create_command(4, 255, color, 0)
    }
}
