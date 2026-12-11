module precision_agriculture::farm_network {
    use sui::object::{Self, UID, ID};
    use sui::tx_context::{Self, TxContext};
    use sui::transfer;
    use sui::event;
    use sui::clock::{Self, Clock};
    use sui::table::{Self, Table};
    use std::string::{Self, String};
    use std::vector;

    /// Error codes
    const E_NOT_FARM_OWNER: u64 = 200;
    const E_INSUFFICIENT_STAKE: u64 = 201;
    const E_SENSOR_OFFLINE: u64 = 202;
    const E_INVALID_CROP_TYPE: u64 = 203;
    const E_WEATHER_DATA_STALE: u64 = 204;
    const E_INVALID_PARAMETERS: u64 = 205;

    /// Temperature is stored as (celsius * 100) + TEMP_OFFSET to avoid negative u64 values.
    /// So 0°C = 50000, 35°C = 53500, -10°C = 49000.
    const TEMP_OFFSET: u64 = 50000;

    /// Farm object representing a physical agricultural operation
    public struct Farm has key, store {
        id: UID,
        agent: address,
        location: Location,
        size_hectares: u64,
        crop_type: String,
        soil_type: String,
        irrigation_system: bool,
        total_sensors: u64,
        active_sensors: u64,
        total_yield: u64, // in kg
        predicted_yield: u64,
        weather_risk_score: u64, // 0-100
        insurance_coverage: u64,
        stake_amount: u64,
        reputation_score: u64,
        created_at: u64,
        last_updated: u64,
        metadata: Table<String, String>,
    }

    /// IoT Sensor for agricultural monitoring
    public struct AgriculturalSensor has key, store {
        id: UID,
        farm_id: ID,
        sensor_type: SensorType,
        location: Location,
        last_reading: SensorReading,
        calibration_date: u64,
        accuracy_score: u64, // 0-100
        battery_level: u64, // 0-100
        is_active: bool,
        total_readings: u64,
        created_at: u64,
    }

    /// Sensor types for different agricultural data
    public struct SensorType has store, copy, drop {
        soil_moisture: bool,
        temperature: bool,
        humidity: bool,
        light_intensity: bool,
        ph_level: bool,
        nitrogen_level: bool,
        wind_speed: bool,
        rainfall: bool,
    }

    /// Sensor reading data.
    /// temperature: (celsius * 100) + TEMP_OFFSET — see constant above.
    public struct SensorReading has store, copy, drop {
        timestamp: u64,
        soil_moisture: u64, // percentage
        temperature: u64,   // (celsius * 100) + TEMP_OFFSET
        humidity: u64,      // percentage
        light_intensity: u64, // lux
        ph_level: u64,      // pH * 100
        nitrogen_level: u64, // ppm
        wind_speed: u64,    // km/h
        rainfall: u64,      // mm
    }

    /// Weather prediction and risk assessment.
    /// temperature_forecast: each entry is (celsius * 100) + TEMP_OFFSET.
    public struct WeatherPrediction has key, store {
        id: UID,
        farm_id: ID,
        prediction_date: u64,
        temperature_forecast: vector<u64>,
        rainfall_forecast: vector<u64>,
        wind_forecast: vector<u64>,
        risk_factors: vector<String>,
        confidence_score: u64, // 0-100
        ai_model_version: String,
        created_at: u64,
    }

    /// Yield prediction using AI models
    public struct YieldPrediction has key, store {
        id: UID,
        farm_id: ID,
        prediction_date: u64,
        predicted_yield: u64, // kg
        confidence_interval: u64, // percentage
        factors: vector<String>,
        ai_model_version: String,
        created_at: u64,
    }

    /// Insurance contract for weather protection
    public struct CropInsurance has key, store {
        id: UID,
        farm_id: ID,
        coverage_amount: u64,
        premium_amount: u64,
        deductible: u64,
        coverage_period_start: u64,
        coverage_period_end: u64,
        risk_score: u64,
        is_active: bool,
        claims_filed: u64,
        total_payouts: u64,
    }

    /// Location data
    public struct Location has store, copy, drop {
        latitude: u64,  // scaled integer
        longitude: u64, // scaled integer
        altitude: u64,  // meters
        accuracy: u64,  // meters
    }

    /// Events
    public struct FarmRegistered has copy, drop {
        farm_id: ID,
        agent: address,
        location: Location,
        crop_type: String,
        timestamp: u64,
    }

    public struct SensorDeployed has copy, drop {
        sensor_id: ID,
        farm_id: ID,
        sensor_type: SensorType,
        timestamp: u64,
    }

    public struct WeatherPredictionUpdated has copy, drop {
        prediction_id: ID,
        farm_id: ID,
        risk_score: u64,
        timestamp: u64,
    }

    public struct YieldPredictionUpdated has copy, drop {
        prediction_id: ID,
        farm_id: ID,
        predicted_yield: u64,
        confidence: u64,
        timestamp: u64,
    }

    public struct InsuranceClaimFiled has copy, drop {
        insurance_id: ID,
        farm_id: ID,
        claim_amount: u64,
        reason: String,
        timestamp: u64,
    }

    // ==================== Constructor helpers (used by tests) ====================

    public fun create_location(latitude: u64, longitude: u64, altitude: u64, accuracy: u64): Location {
        Location { latitude, longitude, altitude, accuracy }
    }

    public fun create_sensor_type(
        soil_moisture: bool,
        temperature: bool,
        humidity: bool,
        light_intensity: bool,
        ph_level: bool,
        nitrogen_level: bool,
        wind_speed: bool,
        rainfall: bool,
    ): SensorType {
        SensorType { soil_moisture, temperature, humidity, light_intensity, ph_level, nitrogen_level, wind_speed, rainfall }
    }

    /// temperature parameter is raw (celsius * 100) + TEMP_OFFSET.
    public fun create_sensor_reading(
        timestamp: u64,
        soil_moisture: u64,
        temperature: u64,
        humidity: u64,
        light_intensity: u64,
        ph_level: u64,
        nitrogen_level: u64,
        wind_speed: u64,
        rainfall: u64,
    ): SensorReading {
        SensorReading { timestamp, soil_moisture, temperature, humidity, light_intensity, ph_level, nitrogen_level, wind_speed, rainfall }
    }

    // ==================== Entry functions ====================

    /// Register a new farm
    public fun register_farm(
        location: Location,
        size_hectares: u64,
        crop_type: String,
        soil_type: String,
        irrigation_system: bool,
        stake_amount: u64,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let sender = tx_context::sender(ctx);
        let now = clock::timestamp_ms(clock);

        let farm = Farm {
            id: object::new(ctx),
            agent: sender,
            location,
            size_hectares,
            crop_type,
            soil_type,
            irrigation_system,
            total_sensors: 0,
            active_sensors: 0,
            total_yield: 0,
            predicted_yield: 0,
            weather_risk_score: 50, // default medium risk
            insurance_coverage: 0,
            stake_amount,
            reputation_score: 100, // default perfect score
            created_at: now,
            last_updated: now,
            metadata: table::new(ctx),
        };

        let farm_id = object::id(&farm);

        event::emit(FarmRegistered {
            farm_id,
            agent: sender,
            location,
            crop_type,
            timestamp: now,
        });

        transfer::share_object(farm);
    }

    /// Deploy a new sensor to a farm
    public fun deploy_sensor(
        farm: &mut Farm,
        sensor_type: SensorType,
        location: Location,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        assert!(tx_context::sender(ctx) == farm.agent, E_NOT_FARM_OWNER);

        let now = clock::timestamp_ms(clock);

        let sensor = AgriculturalSensor {
            id: object::new(ctx),
            farm_id: object::id(farm),
            sensor_type,
            location,
            last_reading: SensorReading {
                timestamp: now,
                soil_moisture: 0,
                temperature: TEMP_OFFSET, // 0°C default
                humidity: 0,
                light_intensity: 0,
                ph_level: 0,
                nitrogen_level: 0,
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

        farm.total_sensors = farm.total_sensors + 1;
        farm.active_sensors = farm.active_sensors + 1;
        farm.last_updated = now;

        let sensor_id = object::id(&sensor);

        event::emit(SensorDeployed {
            sensor_id,
            farm_id: object::id(farm),
            sensor_type,
            timestamp: now,
        });

        transfer::share_object(sensor);
    }

    /// Update sensor readings
    public fun update_sensor_reading(
        sensor: &mut AgriculturalSensor,
        reading: SensorReading,
        clock: &Clock,
        _ctx: &mut TxContext
    ) {
        assert!(sensor.is_active, E_SENSOR_OFFLINE);
        assert!(sensor.battery_level > 10, E_SENSOR_OFFLINE);

        sensor.last_reading = reading;
        sensor.total_readings = sensor.total_readings + 1;
        sensor.battery_level = sensor.battery_level - 1; // simulate battery drain
    }

    /// Create weather prediction using AI models
    public fun create_weather_prediction(
        farm: &Farm,
        temperature_forecast: vector<u64>,
        rainfall_forecast: vector<u64>,
        wind_forecast: vector<u64>,
        risk_factors: vector<String>,
        confidence_score: u64,
        ai_model_version: String,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let now = clock::timestamp_ms(clock);

        let prediction = WeatherPrediction {
            id: object::new(ctx),
            farm_id: object::id(farm),
            prediction_date: now,
            temperature_forecast,
            rainfall_forecast,
            wind_forecast,
            risk_factors,
            confidence_score,
            ai_model_version,
            created_at: now,
        };

        let prediction_id = object::id(&prediction);

        event::emit(WeatherPredictionUpdated {
            prediction_id,
            farm_id: object::id(farm),
            risk_score: 50, // calculate based on forecast
            timestamp: now,
        });

        transfer::share_object(prediction);
    }

    /// Create yield prediction using AI models
    public fun create_yield_prediction(
        farm: &Farm,
        predicted_yield: u64,
        confidence_interval: u64,
        factors: vector<String>,
        ai_model_version: String,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let now = clock::timestamp_ms(clock);

        let prediction = YieldPrediction {
            id: object::new(ctx),
            farm_id: object::id(farm),
            prediction_date: now,
            predicted_yield,
            confidence_interval,
            factors,
            ai_model_version,
            created_at: now,
        };

        let prediction_id = object::id(&prediction);

        event::emit(YieldPredictionUpdated {
            prediction_id,
            farm_id: object::id(farm),
            predicted_yield,
            confidence: confidence_interval,
            timestamp: now,
        });

        transfer::share_object(prediction);
    }

    /// Create crop insurance contract
    public fun create_insurance(
        farm: &Farm,
        coverage_amount: u64,
        premium_amount: u64,
        deductible: u64,
        coverage_period_start: u64,
        coverage_period_end: u64,
        risk_score: u64,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        let _now = clock::timestamp_ms(clock);

        let insurance = CropInsurance {
            id: object::new(ctx),
            farm_id: object::id(farm),
            coverage_amount,
            premium_amount,
            deductible,
            coverage_period_start,
            coverage_period_end,
            risk_score,
            is_active: true,
            claims_filed: 0,
            total_payouts: 0,
        };

        transfer::share_object(insurance);
    }

    /// File insurance claim
    public fun file_insurance_claim(
        insurance: &mut CropInsurance,
        claim_amount: u64,
        reason: String,
        clock: &Clock,
        _ctx: &mut TxContext
    ) {
        assert!(insurance.is_active, E_INVALID_PARAMETERS);
        let now = clock::timestamp_ms(clock);
        assert!(now >= insurance.coverage_period_start, E_INVALID_PARAMETERS);
        assert!(now <= insurance.coverage_period_end, E_INVALID_PARAMETERS);

        insurance.claims_filed = insurance.claims_filed + 1;

        event::emit(InsuranceClaimFiled {
            insurance_id: object::id(insurance),
            farm_id: insurance.farm_id,
            claim_amount,
            reason,
            timestamp: now,
        });
    }

    /// Update farm yield data
    public fun update_farm_yield(
        farm: &mut Farm,
        actual_yield: u64,
        clock: &Clock,
        ctx: &mut TxContext
    ) {
        assert!(tx_context::sender(ctx) == farm.agent, E_NOT_FARM_OWNER);

        farm.total_yield = farm.total_yield + actual_yield;
        farm.last_updated = clock::timestamp_ms(clock);
    }

    /// Calculate weather risk score based on predictions.
    /// temperature_forecast entries use (celsius * 100) + TEMP_OFFSET encoding.
    /// Hot threshold: >35°C = 53500 (TEMP_OFFSET + 3500).
    /// Cold threshold: <-10°C = 49000 (TEMP_OFFSET - 1000).
    public fun calculate_weather_risk(
        temperature_forecast: &vector<u64>,
        rainfall_forecast: &vector<u64>,
        _wind_forecast: &vector<u64>
    ): u64 {
        // Simple risk calculation - in production would use ML models
        let risk_score = 50; // base risk

        // Add risk for extreme temperatures
        let mut temp_risk = 0;
        let mut i = 0;
        while (i < vector::length(temperature_forecast)) {
            let temp = *vector::borrow(temperature_forecast, i);
            // >35°C or < -10°C (using offset encoding)
            if (temp > TEMP_OFFSET + 3500 || temp < TEMP_OFFSET - 1000) {
                temp_risk = temp_risk + 10;
            };
            i = i + 1;
        };

        // Add risk for heavy rainfall
        let mut rain_risk = 0;
        let mut j = 0;
        while (j < vector::length(rainfall_forecast)) {
            let rain = *vector::borrow(rainfall_forecast, j);
            if (rain > 50) { // >50mm rainfall
                rain_risk = rain_risk + 5;
            };
            j = j + 1;
        };

        risk_score + temp_risk + rain_risk
    }

    /// Get farm statistics
    public fun get_farm_stats(farm: &Farm): (u64, u64, u64, u64) {
        (farm.total_sensors, farm.active_sensors, farm.total_yield, farm.reputation_score)
    }

    /// Update farm reputation based on performance
    public fun update_farm_reputation(
        farm: &mut Farm,
        new_score: u64,
        ctx: &mut TxContext
    ) {
        assert!(tx_context::sender(ctx) == farm.agent, E_NOT_FARM_OWNER);
        farm.reputation_score = new_score;
    }
}
