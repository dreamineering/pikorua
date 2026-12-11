module smart_city::urban_infrastructure {
    use sui::object::{Self, UID, ID};
    use sui::tx_context::{Self, TxContext};
    use sui::transfer;
    use sui::event;
    use sui::clock::{Self, Clock};
    use sui::table::{Self, Table};
    use std::string::{Self, String};
    use std::vector;

    /// Error codes
    const E_NOT_CITY_OPERATOR: u64 = 300;
    const E_INSUFFICIENT_STAKE: u64 = 301;
    const E_SENSOR_OFFLINE: u64 = 302;
    const E_INVALID_ZONE_TYPE: u64 = 303;
    const E_TRAFFIC_DATA_STALE: u64 = 304;

    /// City zone representing a physical urban area
    struct CityZone has key, store {
        id: UID,
        operator: address,
        zone_type: ZoneType,
        location: Location,
        area_sqm: u64,
        population_density: u64, // people per sqm
        traffic_volume: u64,     // vehicles per hour
        air_quality_score: u64,  // 0-100
        noise_level: u64,        // decibels
        energy_consumption: u64, // kWh
        water_usage: u64,        // liters
        waste_generated: u64,    // kg
        total_sensors: u64,
        active_sensors: u64,
        stake_amount: u64,
        reputation_score: u64,
        created_at: u64,
        last_updated: u64,
        metadata: Table<String, String>,
    }

    /// Zone types for different urban functions
    struct ZoneType has store, copy, drop {
        residential: bool,
        commercial: bool,
        industrial: bool,
        transportation: bool,
        green_space: bool,
        mixed_use: bool,
    }

    /// Urban IoT Sensor for city monitoring
    struct UrbanSensor has key, store {
        id: UID,
        zone_id: ID,
        sensor_type: UrbanSensorType,
        location: Location,
        last_reading: UrbanSensorReading,
        calibration_date: u64,
        accuracy_score: u64, // 0-100
        battery_level: u64, // 0-100
        is_active: bool,
        total_readings: u64,
        created_at: u64,
    }

    /// Urban sensor types
    struct UrbanSensorType has store, copy, drop {
        traffic_monitor: bool,
        air_quality: bool,
        noise_monitor: bool,
        waste_level: bool,
        water_quality: bool,
        energy_meter: bool,
        parking_sensor: bool,
        street_light: bool,
        security_camera: bool,
        weather_station: bool,
    }

    /// Urban sensor reading data
    struct UrbanSensorReading has store, copy, drop {
        timestamp: u64,
        traffic_count: u64,      // vehicles per minute
        air_pm25: u64,           // PM2.5 concentration
        air_pm10: u64,           // PM10 concentration
        noise_level: u64,        // decibels
        waste_level: u64,        // percentage full
        water_ph: u64,           // pH * 100
        water_turbidity: u64,    // NTU
        energy_consumption: u64, // watts
        parking_occupancy: u64,  // percentage
        light_intensity: u64,    // lux
        temperature: u64,        // celsius * 100 + 50000 offset (so 0°C = 50000)
        humidity: u64,           // percentage
        wind_speed: u64,         // km/h
        rainfall: u64,           // mm
    }

    /// Real-time traffic prediction using AI
    struct TrafficPrediction has key, store {
        id: UID,
        zone_id: ID,
        prediction_date: u64,
        traffic_forecast: vector<u64>, // vehicles per hour
        congestion_score: u64,         // 0-100
        route_optimization: vector<String>,
        ai_model_version: String,
        confidence_score: u64,         // 0-100
        created_at: u64,
    }

    /// Air quality monitoring and prediction
    struct AirQualityPrediction has key, store {
        id: UID,
        zone_id: ID,
        prediction_date: u64,
        pm25_forecast: vector<u64>,
        pm10_forecast: vector<u64>,
        aqi_forecast: vector<u64>,     // Air Quality Index
        health_risk_level: u64,        // 0-100
        recommendations: vector<String>,
        ai_model_version: String,
        created_at: u64,
    }

    /// Smart parking management
    struct ParkingZone has key, store {
        id: UID,
        zone_id: ID,
        total_spaces: u64,
        occupied_spaces: u64,
        reserved_spaces: u64,
        hourly_rate: u64,        // in cents
        dynamic_pricing: bool,
        peak_hours: vector<u64>, // hour of day
        off_peak_rate: u64,      // in cents
        peak_rate: u64,          // in cents
        total_revenue: u64,
        created_at: u64,
    }

    /// Waste management optimization
    struct WasteManagement has key, store {
        id: UID,
        zone_id: ID,
        collection_schedule: vector<u64>, // days of week
        bin_capacity: u64,               // liters
        current_fill_level: u64,         // percentage
        last_collection: u64,
        next_collection: u64,
        recycling_rate: u64,             // percentage
        composting_rate: u64,            // percentage
        total_waste_collected: u64,      // kg
        created_at: u64,
    }

    /// Energy grid management
    struct EnergyGrid has key, store {
        id: UID,
        zone_id: ID,
        total_consumption: u64,      // kWh
        renewable_generation: u64,   // kWh
        grid_stability: u64,         // 0-100
        peak_demand: u64,            // kW
        off_peak_demand: u64,        // kW
        battery_storage: u64,        // kWh
        solar_panels: u64,           // count
        wind_turbines: u64,          // count
        smart_meters: u64,           // count
        created_at: u64,
    }

    /// Location data with high precision (RTK-like)
    struct Location has store, copy, drop {
        latitude: u64,   // scaled integer (1e8)
        longitude: u64,  // scaled integer (1e8)
        altitude: u64,   // meters
        accuracy: u64,   // centimeters (RTK precision)
        rtk_correction: bool,
    }

    /// Events
    struct CityZoneRegistered has copy, drop {
        zone_id: ID,
        operator: address,
        zone_type: ZoneType,
        location: Location,
        timestamp: u64,
    }

    struct UrbanSensorDeployed has copy, drop {
        sensor_id: ID,
        zone_id: ID,
        sensor_type: UrbanSensorType,
        timestamp: u64,
    }

    struct TrafficPredictionUpdated has copy, drop {
        prediction_id: ID,
        zone_id: ID,
        congestion_score: u64,
        timestamp: u64,
    }

    struct AirQualityAlert has copy, drop {
        zone_id: ID,
        aqi_level: u64,
        health_risk: u64,
        recommendations: vector<String>,
        timestamp: u64,
    }

    struct ParkingRevenueGenerated has copy, drop {
        parking_id: ID,
        zone_id: ID,
        revenue: u64,
        spaces_occupied: u64,
        timestamp: u64,
    }

    /// Register a new city zone
    public fun register_city_zone(
        zone_type: ZoneType,
        location: Location,
        area_sqm: u64,
        population_density: u64,
        stake_amount: u64,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let sender = tx_context::sender(ctx);
        let now = clock::timestamp_ms(clock);

        let zone = CityZone {
            id: object::new(ctx),
            operator: sender,
            zone_type,
            location,
            area_sqm,
            population_density,
            traffic_volume: 0,
            air_quality_score: 100, // default good
            noise_level: 50,        // default moderate
            energy_consumption: 0,
            water_usage: 0,
            waste_generated: 0,
            total_sensors: 0,
            active_sensors: 0,
            stake_amount,
            reputation_score: 100, // default perfect
            created_at: now,
            last_updated: now,
            metadata: table::new(ctx),
        };

        let zone_id = object::id(&zone);

        event::emit(CityZoneRegistered {
            zone_id,
            operator: sender,
            zone_type,
            location,
            timestamp: now,
        });

        transfer::share_object(zone);
    }

    /// Deploy an urban sensor to a zone
    public fun deploy_urban_sensor(
        zone: &mut CityZone,
        sensor_type: UrbanSensorType,
        location: Location,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        assert!(tx_context::sender(ctx) == zone.operator, E_NOT_CITY_OPERATOR);

        let now = clock::timestamp_ms(clock);

        let sensor = UrbanSensor {
            id: object::new(ctx),
            zone_id: object::id(zone),
            sensor_type,
            location,
            last_reading: UrbanSensorReading {
                timestamp: now,
                traffic_count: 0,
                air_pm25: 0,
                air_pm10: 0,
                noise_level: 0,
                waste_level: 0,
                water_ph: 0,
                water_turbidity: 0,
                energy_consumption: 0,
                parking_occupancy: 0,
                light_intensity: 0,
                temperature: 0,
                humidity: 0,
                wind_speed: 0,
                rainfall: 0,
            },
            calibration_date: now,
            accuracy_score: 95, // default high accuracy
            battery_level: 100,
            is_active: true,
            total_readings: 0,
            created_at: now,
        };

        zone.total_sensors = zone.total_sensors + 1;
        zone.active_sensors = zone.active_sensors + 1;
        zone.last_updated = now;

        let sensor_id = object::id(&sensor);

        event::emit(UrbanSensorDeployed {
            sensor_id,
            zone_id: object::id(zone),
            sensor_type,
            timestamp: now,
        });

        transfer::share_object(sensor);
    }

    /// Update urban sensor readings
    public fun update_urban_sensor_reading(
        sensor: &mut UrbanSensor,
        reading: UrbanSensorReading,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        assert!(sensor.is_active, E_SENSOR_OFFLINE);
        assert!(sensor.battery_level > 10, E_SENSOR_OFFLINE);

        sensor.last_reading = reading;
        sensor.total_readings = sensor.total_readings + 1;
        sensor.battery_level = sensor.battery_level - 1; // simulate battery drain
    }

    /// Create traffic prediction using AI models
    public fun create_traffic_prediction(
        zone: &CityZone,
        traffic_forecast: vector<u64>,
        congestion_score: u64,
        route_optimization: vector<String>,
        ai_model_version: String,
        confidence_score: u64,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let now = clock::timestamp_ms(clock);

        let prediction = TrafficPrediction {
            id: object::new(ctx),
            zone_id: object::id(zone),
            prediction_date: now,
            traffic_forecast,
            congestion_score,
            route_optimization,
            ai_model_version,
            confidence_score,
            created_at: now,
        };

        let prediction_id = object::id(&prediction);

        event::emit(TrafficPredictionUpdated {
            prediction_id,
            zone_id: object::id(zone),
            congestion_score,
            timestamp: now,
        });

        transfer::share_object(prediction);
    }

    /// Create air quality prediction
    public fun create_air_quality_prediction(
        zone: &CityZone,
        pm25_forecast: vector<u64>,
        pm10_forecast: vector<u64>,
        aqi_forecast: vector<u64>,
        health_risk_level: u64,
        recommendations: vector<String>,
        ai_model_version: String,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let now = clock::timestamp_ms(clock);

        let prediction = AirQualityPrediction {
            id: object::new(ctx),
            zone_id: object::id(zone),
            prediction_date: now,
            pm25_forecast,
            pm10_forecast,
            aqi_forecast,
            health_risk_level,
            recommendations,
            ai_model_version,
            created_at: now,
        };

        // Check for air quality alerts
        let i = 0;
        while (i < vector::length(&aqi_forecast)) {
            let aqi = *vector::borrow(&aqi_forecast, i);
            if (aqi > 150) { // Unhealthy level
                event::emit(AirQualityAlert {
                    zone_id: object::id(zone),
                    aqi_level: aqi,
                    health_risk: health_risk_level,
                    recommendations,
                    timestamp: now,
                });
                break;
            };
            i = i + 1;
        };

        transfer::share_object(prediction);
    }

    /// Create smart parking zone
    public fun create_parking_zone(
        zone: &CityZone,
        total_spaces: u64,
        hourly_rate: u64,
        dynamic_pricing: bool,
        peak_hours: vector<u64>,
        off_peak_rate: u64,
        peak_rate: u64,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let now = clock::timestamp_ms(clock);

        let parking = ParkingZone {
            id: object::new(ctx),
            zone_id: object::id(zone),
            total_spaces,
            occupied_spaces: 0,
            reserved_spaces: 0,
            hourly_rate,
            dynamic_pricing,
            peak_hours,
            off_peak_rate,
            peak_rate,
            total_revenue: 0,
            created_at: now,
        };

        transfer::share_object(parking);
    }

    /// Update parking occupancy and generate revenue
    public fun update_parking_occupancy(
        parking: &mut ParkingZone,
        occupied_spaces: u64,
        duration_hours: u64,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let now = clock::timestamp_ms(clock);
        let hour_of_day = (now / 3600000) % 24; // Extract hour from timestamp

        // Calculate rate based on time
        let rate = if (parking.dynamic_pricing) {
            let is_peak = false;
            let i = 0;
            while (i < vector::length(&parking.peak_hours)) {
                if (*vector::borrow(&parking.peak_hours, i) == hour_of_day) {
                    is_peak = true;
                    break;
                };
                i = i + 1;
            };
            if (is_peak) { parking.peak_rate } else { parking.off_peak_rate }
        } else {
            parking.hourly_rate
        };

        let revenue = occupied_spaces * rate * duration_hours;
        parking.occupied_spaces = occupied_spaces;
        parking.total_revenue = parking.total_revenue + revenue;

        event::emit(ParkingRevenueGenerated {
            parking_id: object::id(parking),
            zone_id: parking.zone_id,
            revenue,
            spaces_occupied: occupied_spaces,
            timestamp: now,
        });
    }

    /// Create waste management system
    public fun create_waste_management(
        zone: &CityZone,
        collection_schedule: vector<u64>,
        bin_capacity: u64,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let now = clock::timestamp_ms(clock);

        let waste = WasteManagement {
            id: object::new(ctx),
            zone_id: object::id(zone),
            collection_schedule,
            bin_capacity,
            current_fill_level: 0,
            last_collection: now,
            next_collection: now + 86400000, // 24 hours in ms
            recycling_rate: 30, // default 30%
            composting_rate: 10, // default 10%
            total_waste_collected: 0,
            created_at: now,
        };

        transfer::share_object(waste);
    }

    /// Create energy grid management
    public fun create_energy_grid(
        zone: &CityZone,
        total_consumption: u64,
        renewable_generation: u64,
        solar_panels: u64,
        wind_turbines: u64,
        battery_storage: u64,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let now = clock::timestamp_ms(clock);

        let grid = EnergyGrid {
            id: object::new(ctx),
            zone_id: object::id(zone),
            total_consumption,
            renewable_generation,
            grid_stability: 95, // default high stability
            peak_demand: total_consumption / 24, // rough estimate
            off_peak_demand: total_consumption / 48, // rough estimate
            battery_storage,
            solar_panels,
            wind_turbines,
            smart_meters: 0,
            created_at: now,
        };

        transfer::share_object(grid);
    }

    /// Calculate air quality index from PM2.5 and PM10
    public fun calculate_aqi(pm25: u64, pm10: u64): u64 {
        // Simple AQI calculation - in production would use EPA standards
        let aqi_pm25 = if (pm25 <= 12) { 50 } 
                      else if (pm25 <= 35) { 100 }
                      else if (pm25 <= 55) { 150 }
                      else if (pm25 <= 150) { 200 }
                      else { 300 };

        let aqi_pm10 = if (pm10 <= 54) { 50 }
                      else if (pm10 <= 154) { 100 }
                      else if (pm10 <= 254) { 150 }
                      else if (pm10 <= 354) { 200 }
                      else { 300 };

        if (aqi_pm25 > aqi_pm10) { aqi_pm25 } else { aqi_pm10 }
    }

    /// Get zone statistics
    public fun get_zone_stats(zone: &CityZone): (u64, u64, u64, u64) {
        (zone.total_sensors, zone.active_sensors, zone.traffic_volume, zone.reputation_score)
    }

    /// Update zone reputation based on performance
    public fun update_zone_reputation(
        zone: &mut CityZone,
        new_score: u64,
        ctx: &mut TxContext
    ) {
        assert!(tx_context::sender(ctx) == zone.operator, E_NOT_CITY_OPERATOR);
        zone.reputation_score = new_score;
    }
}
