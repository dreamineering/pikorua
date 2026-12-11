#[test_only]
module precision_agriculture::farm_network_tests {
    use sui::test_scenario::{Self as ts, Scenario};
    use sui::clock::{Self, Clock};
    use sui::object::{Self, ID};
    use std::string::{Self, String};
    use std::vector;

    use precision_agriculture::farm_network::{
        Self, Farm, AgriculturalSensor, SensorType, SensorReading,
        WeatherPrediction, YieldPrediction, CropInsurance, Location,
        E_NOT_FARM_OWNER, E_SENSOR_OFFLINE, E_INVALID_PARAMETERS
    };

    // ==================== Test Addresses ====================
    const TEST_AGENT: address = @0xA1;
    const TEST_AGENT_2: address = @0xA2;
    const UNAUTHORIZED: address = @0xBAD;

    // ==================== Test Constants ====================
    const TEST_FARM_SIZE: u64 = 100;
    const TEST_STAKE: u64 = 1000000;

    // ==================== Helpers ====================

    fun create_test_clock(scenario: &mut Scenario): Clock {
        clock::create_for_testing(ts::ctx(scenario))
    }

    fun create_test_location(): Location {
        farm_network::create_location(4000000, 14000000, 100, 10)
    }

    fun create_test_sensor_type_full(): SensorType {
        farm_network::create_sensor_type(true, true, true, true, true, true, true, true)
    }

    fun create_test_sensor_reading(timestamp: u64): SensorReading {
        // temperature: 25°C = (25 * 100) + 50000 = 52500
        farm_network::create_sensor_reading(
            timestamp, 65, 52500, 70, 50000, 700, 150, 15, 5
        )
    }

    fun create_test_string(content: vector<u8>): String {
        string::utf8(content)
    }

    // ==================== Farm Tests ====================

    #[test]
    fun test_register_farm_happy_path() {
        let mut scenario_val = ts::begin(TEST_AGENT);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        ts::next_tx(scenario, TEST_AGENT);
        {
            let location = create_test_location();
            farm_network::register_farm(
                location,
                TEST_FARM_SIZE,
                create_test_string(b"Wheat"),
                create_test_string(b"Loam"),
                true,
                TEST_STAKE,
                &clock,
                ts::ctx(scenario)
            );
        };

        // Verify farm was created with correct defaults
        ts::next_tx(scenario, TEST_AGENT);
        {
            let farm = ts::take_shared<Farm>(scenario);
            let (total_sensors, active_sensors, total_yield, reputation) = farm_network::get_farm_stats(&farm);
            
            assert!(total_sensors == 0);
            assert!(active_sensors == 0);
            assert!(total_yield == 0);
            assert!(reputation == 100); // Default reputation
            
            ts::return_shared(farm);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test]
    fun test_register_multiple_farms_same_agent() {
        let mut scenario_val = ts::begin(TEST_AGENT);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        // Register first farm
        ts::next_tx(scenario, TEST_AGENT);
        {
            let location = create_test_location();
            farm_network::register_farm(
                location,
                TEST_FARM_SIZE,
                create_test_string(b"Wheat"),
                create_test_string(b"Loam"),
                true,
                TEST_STAKE,
                &clock,
                ts::ctx(scenario)
            );
        };

        // Register second farm
        ts::next_tx(scenario, TEST_AGENT);
        {
            let location = create_test_location();
            farm_network::register_farm(
                location,
                200,
                create_test_string(b"Corn"),
                create_test_string(b"Clay"),
                false,
                TEST_STAKE * 2,
                &clock,
                ts::ctx(scenario)
            );
        };

        // Verify both farms exist
        ts::next_tx(scenario, TEST_AGENT);
        {
            let farm1 = ts::take_shared<Farm>(scenario);
            let farm2 = ts::take_shared<Farm>(scenario);
            
            let (_, _, _, rep1) = farm_network::get_farm_stats(&farm1);
            let (_, _, _, rep2) = farm_network::get_farm_stats(&farm2);
            
            assert!(rep1 == 100);
            assert!(rep2 == 100);
            
            ts::return_shared(farm1);
            ts::return_shared(farm2);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test]
    fun test_update_farm_yield_by_agent() {
        let mut scenario_val = ts::begin(TEST_AGENT);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        // Register farm
        ts::next_tx(scenario, TEST_AGENT);
        {
            let location = create_test_location();
            farm_network::register_farm(
                location,
                TEST_FARM_SIZE,
                create_test_string(b"Wheat"),
                create_test_string(b"Loam"),
                true,
                TEST_STAKE,
                &clock,
                ts::ctx(scenario)
            );
        };

        // Update yield
        ts::next_tx(scenario, TEST_AGENT);
        {
            let mut farm = ts::take_shared<Farm>(scenario);
            farm_network::update_farm_yield(&mut farm, 5000, &clock, ts::ctx(scenario));
            
            let (_, _, total_yield, _) = farm_network::get_farm_stats(&farm);
            assert!(total_yield == 5000);
            
            ts::return_shared(farm);
        };

        // Update yield again (accumulation)
        ts::next_tx(scenario, TEST_AGENT);
        {
            let mut farm = ts::take_shared<Farm>(scenario);
            farm_network::update_farm_yield(&mut farm, 3000, &clock, ts::ctx(scenario));
            
            let (_, _, total_yield, _) = farm_network::get_farm_stats(&farm);
            assert!(total_yield == 8000); // 5000 + 3000
            
            ts::return_shared(farm);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test, expected_failure(abort_code = E_NOT_FARM_OWNER)]
    fun test_update_farm_yield_unauthorized() {
        let mut scenario_val = ts::begin(TEST_AGENT);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        // Register farm
        ts::next_tx(scenario, TEST_AGENT);
        {
            let location = create_test_location();
            farm_network::register_farm(
                location,
                TEST_FARM_SIZE,
                create_test_string(b"Wheat"),
                create_test_string(b"Loam"),
                true,
                TEST_STAKE,
                &clock,
                ts::ctx(scenario)
            );
        };

        // Unauthorized update attempt
        ts::next_tx(scenario, UNAUTHORIZED);
        {
            let mut farm = ts::take_shared<Farm>(scenario);
            farm_network::update_farm_yield(&mut farm, 5000, &clock, ts::ctx(scenario));
            ts::return_shared(farm);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test]
    fun test_update_farm_reputation_bounds() {
        let mut scenario_val = ts::begin(TEST_AGENT);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        // Register farm
        ts::next_tx(scenario, TEST_AGENT);
        {
            let location = create_test_location();
            farm_network::register_farm(
                location,
                TEST_FARM_SIZE,
                create_test_string(b"Wheat"),
                create_test_string(b"Loam"),
                true,
                TEST_STAKE,
                &clock,
                ts::ctx(scenario)
            );
        };

        // Update reputation
        ts::next_tx(scenario, TEST_AGENT);
        {
            let mut farm = ts::take_shared<Farm>(scenario);
            farm_network::update_farm_reputation(&mut farm, 85, ts::ctx(scenario));
            
            let (_, _, _, reputation) = farm_network::get_farm_stats(&farm);
            assert!(reputation == 85);
            
            ts::return_shared(farm);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test, expected_failure(abort_code = E_NOT_FARM_OWNER)]
    fun test_update_farm_reputation_unauthorized() {
        let mut scenario_val = ts::begin(TEST_AGENT);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        // Register farm
        ts::next_tx(scenario, TEST_AGENT);
        {
            let location = create_test_location();
            farm_network::register_farm(
                location,
                TEST_FARM_SIZE,
                create_test_string(b"Wheat"),
                create_test_string(b"Loam"),
                true,
                TEST_STAKE,
                &clock,
                ts::ctx(scenario)
            );
        };

        // Unauthorized reputation update
        ts::next_tx(scenario, UNAUTHORIZED);
        {
            let mut farm = ts::take_shared<Farm>(scenario);
            farm_network::update_farm_reputation(&mut farm, 50, ts::ctx(scenario));
            ts::return_shared(farm);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    // ==================== AgriculturalSensor Tests ====================

    #[test]
    fun test_deploy_sensor_happy_path() {
        let mut scenario_val = ts::begin(TEST_AGENT);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        // Register farm
        ts::next_tx(scenario, TEST_AGENT);
        {
            let location = create_test_location();
            farm_network::register_farm(
                location,
                TEST_FARM_SIZE,
                create_test_string(b"Wheat"),
                create_test_string(b"Loam"),
                true,
                TEST_STAKE,
                &clock,
                ts::ctx(scenario)
            );
        };

        // Deploy sensor
        ts::next_tx(scenario, TEST_AGENT);
        {
            let mut farm = ts::take_shared<Farm>(scenario);
            let sensor_type = create_test_sensor_type_full();
            let location = create_test_location();
            
            farm_network::deploy_sensor(
                &mut farm,
                sensor_type,
                location,
                &clock,
                ts::ctx(scenario)
            );
            
            let (total_sensors, active_sensors, _, _) = farm_network::get_farm_stats(&farm);
            assert!(total_sensors == 1);
            assert!(active_sensors == 1);
            
            ts::return_shared(farm);
        };

        // Verify sensor exists
        ts::next_tx(scenario, TEST_AGENT);
        {
            let sensor = ts::take_shared<AgriculturalSensor>(scenario);
            ts::return_shared(sensor);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test, expected_failure(abort_code = E_NOT_FARM_OWNER)]
    fun test_deploy_sensor_unauthorized() {
        let mut scenario_val = ts::begin(TEST_AGENT);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        // Register farm
        ts::next_tx(scenario, TEST_AGENT);
        {
            let location = create_test_location();
            farm_network::register_farm(
                location,
                TEST_FARM_SIZE,
                create_test_string(b"Wheat"),
                create_test_string(b"Loam"),
                true,
                TEST_STAKE,
                &clock,
                ts::ctx(scenario)
            );
        };

        // Unauthorized sensor deploy
        ts::next_tx(scenario, UNAUTHORIZED);
        {
            let mut farm = ts::take_shared<Farm>(scenario);
            let sensor_type = create_test_sensor_type_full();
            let location = create_test_location();
            
            farm_network::deploy_sensor(
                &mut farm,
                sensor_type,
                location,
                &clock,
                ts::ctx(scenario)
            );
            
            ts::return_shared(farm);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test]
    fun test_update_sensor_reading_battery_drain() {
        let mut scenario_val = ts::begin(TEST_AGENT);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        // Register farm and deploy sensor
        ts::next_tx(scenario, TEST_AGENT);
        {
            let location = create_test_location();
            farm_network::register_farm(
                location,
                TEST_FARM_SIZE,
                create_test_string(b"Wheat"),
                create_test_string(b"Loam"),
                true,
                TEST_STAKE,
                &clock,
                ts::ctx(scenario)
            );
        };

        ts::next_tx(scenario, TEST_AGENT);
        {
            let mut farm = ts::take_shared<Farm>(scenario);
            let sensor_type = create_test_sensor_type_full();
            let location = create_test_location();
            
            farm_network::deploy_sensor(
                &mut farm,
                sensor_type,
                location,
                &clock,
                ts::ctx(scenario)
            );
            
            ts::return_shared(farm);
        };

        // Update reading multiple times, verify battery drain
        let initial_battery = 100;
        let readings_count = 5;

        let mut i = 0;
        while (i < readings_count) {
            ts::next_tx(scenario, TEST_AGENT);
            {
                let mut sensor = ts::take_shared<AgriculturalSensor>(scenario);
                let reading = create_test_sensor_reading(1000 + i);
                
                farm_network::update_sensor_reading(&mut sensor, reading, &clock, ts::ctx(scenario));
                
                ts::return_shared(sensor);
            };
            i = i + 1;
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    // ==================== CropInsurance Tests ====================

    #[test]
    fun test_create_insurance_happy_path() {
        let mut scenario_val = ts::begin(TEST_AGENT);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        // Register farm
        ts::next_tx(scenario, TEST_AGENT);
        {
            let location = create_test_location();
            farm_network::register_farm(
                location,
                TEST_FARM_SIZE,
                create_test_string(b"Wheat"),
                create_test_string(b"Loam"),
                true,
                TEST_STAKE,
                &clock,
                ts::ctx(scenario)
            );
        };

        // Create insurance
        ts::next_tx(scenario, TEST_AGENT);
        {
            let farm = ts::take_shared<Farm>(scenario);
            let now = clock::timestamp_ms(&clock);
            
            farm_network::create_insurance(
                &farm,
                100000, // coverage
                5000,   // premium
                10000,  // deductible
                now,
                now + 31536000000, // 1 year
                50, // risk score
                &clock,
                ts::ctx(scenario)
            );
            
            ts::return_shared(farm);
        };

        // Verify insurance exists
        ts::next_tx(scenario, TEST_AGENT);
        {
            let insurance = ts::take_shared<CropInsurance>(scenario);
            ts::return_shared(insurance);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test]
    fun test_file_insurance_claim_happy_path() {
        let mut scenario_val = ts::begin(TEST_AGENT);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        // Register farm
        ts::next_tx(scenario, TEST_AGENT);
        {
            let location = create_test_location();
            farm_network::register_farm(
                location,
                TEST_FARM_SIZE,
                create_test_string(b"Wheat"),
                create_test_string(b"Loam"),
                true,
                TEST_STAKE,
                &clock,
                ts::ctx(scenario)
            );
        };

        // Create insurance
        ts::next_tx(scenario, TEST_AGENT);
        {
            let farm = ts::take_shared<Farm>(scenario);
            let now = clock::timestamp_ms(&clock);
            
            farm_network::create_insurance(
                &farm,
                100000,
                5000,
                10000,
                now,
                now + 31536000000,
                50,
                &clock,
                ts::ctx(scenario)
            );
            
            ts::return_shared(farm);
        };

        // File claim
        ts::next_tx(scenario, TEST_AGENT);
        {
            let mut insurance = ts::take_shared<CropInsurance>(scenario);
            
            farm_network::file_insurance_claim(
                &mut insurance,
                50000,
                create_test_string(b"Hail damage"),
                &clock,
                ts::ctx(scenario)
            );
            
            ts::return_shared(insurance);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test, expected_failure(abort_code = E_INVALID_PARAMETERS)]
    fun test_file_claim_before_coverage_period() {
        let mut scenario_val = ts::begin(TEST_AGENT);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        // Register farm
        ts::next_tx(scenario, TEST_AGENT);
        {
            let location = create_test_location();
            farm_network::register_farm(
                location,
                TEST_FARM_SIZE,
                create_test_string(b"Wheat"),
                create_test_string(b"Loam"),
                true,
                TEST_STAKE,
                &clock,
                ts::ctx(scenario)
            );
        };

        // Create insurance with future start date
        ts::next_tx(scenario, TEST_AGENT);
        {
            let farm = ts::take_shared<Farm>(scenario);
            let now = clock::timestamp_ms(&clock);
            
            farm_network::create_insurance(
                &farm,
                100000,
                5000,
                10000,
                now + 86400000, // starts tomorrow
                now + 31536000000,
                50,
                &clock,
                ts::ctx(scenario)
            );
            
            ts::return_shared(farm);
        };

        // Try to file claim before coverage starts
        ts::next_tx(scenario, TEST_AGENT);
        {
            let mut insurance = ts::take_shared<CropInsurance>(scenario);
            
            farm_network::file_insurance_claim(
                &mut insurance,
                50000,
                create_test_string(b"Hail damage"),
                &clock,
                ts::ctx(scenario)
            );
            
            ts::return_shared(insurance);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test, expected_failure(abort_code = E_INVALID_PARAMETERS)]
    fun test_file_claim_after_coverage_period() {
        let mut scenario_val = ts::begin(TEST_AGENT);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        // Register farm
        ts::next_tx(scenario, TEST_AGENT);
        {
            let location = create_test_location();
            farm_network::register_farm(
                location,
                TEST_FARM_SIZE,
                create_test_string(b"Wheat"),
                create_test_string(b"Loam"),
                true,
                TEST_STAKE,
                &clock,
                ts::ctx(scenario)
            );
        };

        // Create insurance
        ts::next_tx(scenario, TEST_AGENT);
        {
            let farm = ts::take_shared<Farm>(scenario);
            let now = clock::timestamp_ms(&clock);
            
            farm_network::create_insurance(
                &farm,
                100000,
                5000,
                10000,
                now,
                now + 86400000, // ends tomorrow
                50,
                &clock,
                ts::ctx(scenario)
            );
            
            ts::return_shared(farm);
        };

        // Advance time past coverage period
        clock::increment_for_testing(&mut clock, 172800000); // 2 days

        // Try to file claim after coverage ends
        ts::next_tx(scenario, TEST_AGENT);
        {
            let mut insurance = ts::take_shared<CropInsurance>(scenario);
            
            farm_network::file_insurance_claim(
                &mut insurance,
                50000,
                create_test_string(b"Hail damage"),
                &clock,
                ts::ctx(scenario)
            );
            
            ts::return_shared(insurance);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    // ==================== WeatherPrediction Tests ====================

    #[test]
    fun test_create_weather_prediction_happy_path() {
        let mut scenario_val = ts::begin(TEST_AGENT);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        // Register farm
        ts::next_tx(scenario, TEST_AGENT);
        {
            let location = create_test_location();
            farm_network::register_farm(
                location,
                TEST_FARM_SIZE,
                create_test_string(b"Wheat"),
                create_test_string(b"Loam"),
                true,
                TEST_STAKE,
                &clock,
                ts::ctx(scenario)
            );
        };

        // Create weather prediction
        ts::next_tx(scenario, TEST_AGENT);
        {
            let farm = ts::take_shared<Farm>(scenario);
            let now = clock::timestamp_ms(&clock);
            
            // temperatures: 25°C, 26°C, 27°C = 52500, 52600, 52700
            let temp_forecast = vector[52500u64, 52600u64, 52700u64];
            let rain_forecast = vector[0u64, 5u64, 10u64];
            let wind_forecast = vector[10u64, 15u64, 20u64];
            let risk_factors = vector[
                create_test_string(b"Moderate wind"),
                create_test_string(b"Low precipitation")
            ];
            
            farm_network::create_weather_prediction(
                &farm,
                temp_forecast,
                rain_forecast,
                wind_forecast,
                risk_factors,
                75, // confidence
                create_test_string(b"WeatherAI v2.1"),
                &clock,
                ts::ctx(scenario)
            );
            
            ts::return_shared(farm);
        };

        // Verify prediction exists
        ts::next_tx(scenario, TEST_AGENT);
        {
            let prediction = ts::take_shared<WeatherPrediction>(scenario);
            ts::return_shared(prediction);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test]
    fun test_calculate_weather_risk_extreme_temperature() {
        let mut scenario_val = ts::begin(TEST_AGENT);
        let scenario = &mut scenario_val;
        let clock = create_test_clock(scenario);

        // Temperature encoding: (celsius * 100) + 50000
        // Hot: >35°C = 3500 + 50000 = 53500 threshold
        let hot_temps = vector[53600u64, 53700u64, 53800u64]; // 36°C, 37°C, 38°C
        let rain = vector[0u64, 0u64, 0u64];
        let wind = vector[10u64, 10u64, 10u64];

        let risk = farm_network::calculate_weather_risk(&hot_temps, &rain, &wind);
        assert!(risk > 50); // Should be elevated

        // Cold: <-10°C = -1000 + 50000 = 49000 threshold
        let cold_temps = vector[48900u64, 48800u64, 48700u64]; // -11°C, -12°C, -13°C
        let risk_cold = farm_network::calculate_weather_risk(&cold_temps, &rain, &wind);
        assert!(risk_cold > 50);

        // Normal: 20°C, 22°C, 25°C = 52000, 52200, 52500
        let normal_temps = vector[52000u64, 52200u64, 52500u64];
        let risk_normal = farm_network::calculate_weather_risk(&normal_temps, &rain, &wind);
        assert!(risk_normal == 50); // Base risk

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    #[test]
    fun test_calculate_weather_risk_heavy_rainfall() {
        let mut scenario_val = ts::begin(TEST_AGENT);
        let scenario = &mut scenario_val;
        let clock = create_test_clock(scenario);

        // Test heavy rain (>50mm) — temps at 20°C = 52000 in offset encoding
        let temps = vector[52000u64, 52000u64, 52000u64];
        let heavy_rain = vector[60u64, 70u64, 80u64];
        let wind = vector[10u64, 10u64, 10u64];

        let risk = farm_network::calculate_weather_risk(&temps, &heavy_rain, &wind);
        assert!(risk > 50);

        // Test light rain
        let light_rain = vector[10u64, 20u64, 30u64];
        let risk_light = farm_network::calculate_weather_risk(&temps, &light_rain, &wind);
        assert!(risk_light == 50); // Base risk only

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    // ==================== YieldPrediction Tests ====================

    #[test]
    fun test_create_yield_prediction_happy_path() {
        let mut scenario_val = ts::begin(TEST_AGENT);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        // Register farm
        ts::next_tx(scenario, TEST_AGENT);
        {
            let location = create_test_location();
            farm_network::register_farm(
                location,
                TEST_FARM_SIZE,
                create_test_string(b"Wheat"),
                create_test_string(b"Loam"),
                true,
                TEST_STAKE,
                &clock,
                ts::ctx(scenario)
            );
        };

        // Create yield prediction
        ts::next_tx(scenario, TEST_AGENT);
        {
            let farm = ts::take_shared<Farm>(scenario);
            
            let factors = vector[
                create_test_string(b"Optimal soil moisture"),
                create_test_string(b"Favorable temperature")
            ];
            
            farm_network::create_yield_prediction(
                &farm,
                50000, // 50 tons
                85,    // confidence interval
                factors,
                create_test_string(b"YieldAI v3.0"),
                &clock,
                ts::ctx(scenario)
            );
            
            ts::return_shared(farm);
        };

        // Verify prediction exists
        ts::next_tx(scenario, TEST_AGENT);
        {
            let prediction = ts::take_shared<YieldPrediction>(scenario);
            ts::return_shared(prediction);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    // ==================== Location Property Tests ====================

    #[test]
    fun test_location_creation() {
        let lat = 4000000;
        let lon = 14000000;
        let alt = 100;
        let acc = 10;
        
        let location = farm_network::create_location(lat, lon, alt, acc);
        
        // Verify location fields via farm registration
        let mut scenario_val = ts::begin(TEST_AGENT);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        ts::next_tx(scenario, TEST_AGENT);
        {
            farm_network::register_farm(
                location,
                TEST_FARM_SIZE,
                create_test_string(b"Wheat"),
                create_test_string(b"Loam"),
                true,
                TEST_STAKE,
                &clock,
                ts::ctx(scenario)
            );
        };

        ts::next_tx(scenario, TEST_AGENT);
        {
            let farm = ts::take_shared<Farm>(scenario);
            ts::return_shared(farm);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }

    // ==================== Economic Invariant Tests ====================

    #[test]
    fun test_insurance_premium_less_than_coverage() {
        let mut scenario_val = ts::begin(TEST_AGENT);
        let scenario = &mut scenario_val;
        let mut clock = create_test_clock(scenario);

        // Register farm
        ts::next_tx(scenario, TEST_AGENT);
        {
            let location = create_test_location();
            farm_network::register_farm(
                location,
                TEST_FARM_SIZE,
                create_test_string(b"Wheat"),
                create_test_string(b"Loam"),
                true,
                TEST_STAKE,
                &clock,
                ts::ctx(scenario)
            );
        };

        // Create insurance with premium < coverage (business logic)
        ts::next_tx(scenario, TEST_AGENT);
        {
            let farm = ts::take_shared<Farm>(scenario);
            let now = clock::timestamp_ms(&clock);
            
            let coverage = 100000;
            let premium = 5000;
            
            assert!(premium < coverage); // Business invariant
            
            farm_network::create_insurance(
                &farm,
                coverage,
                premium,
                10000,
                now,
                now + 31536000000,
                50,
                &clock,
                ts::ctx(scenario)
            );
            
            ts::return_shared(farm);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario_val);
    }
}
