#[test_only]
#[allow(implicit_const_copy)]
module lab_anchor::lab_anchor_tests {
    use lab_anchor::lab_anchor::{Self, Anchor};
    use std::string;
    use sui::test_scenario::{Self as ts};

    const USER: address = @0xA11CE;
    const LAB_ID: vector<u8> = b"lab-npi-1234567890";

    fun valid_hash(): vector<u8> {
        vector[
            0, 1, 2, 3, 4, 5, 6, 7,
            8, 9, 10, 11, 12, 13, 14, 15,
            16, 17, 18, 19, 20, 21, 22, 23,
            24, 25, 26, 27, 28, 29, 30, 31,
        ]
    }

    fun non_zero_id(): ID {
        object::id_from_address(@0xCAFE)
    }

    #[test]
    fun test_create_anchor_records_metadata_without_phi() {
        let mut scenario = ts::begin(USER);

        ts::next_tx(&mut scenario, USER);
        {
            let credential = lab_anchor::new_test_lab_credential_cap(LAB_ID, ts::ctx(&mut scenario));
            let config = lab_anchor::new_test_config(false, ts::ctx(&mut scenario));
            let payload_hash = valid_hash();
            let subject_id = b"subject-001";
            let anchor = lab_anchor::create_anchor(
                &credential,
                &config,
                payload_hash,
                subject_id,
                ts::ctx(&mut scenario),
            );

            assert!(lab_anchor::anchor_id(&anchor) != object::id_from_address(@0x0), 0);
            assert!(lab_anchor::payload_hash(&anchor) == &payload_hash, 1);
            assert!(lab_anchor::subject_id(&anchor) == &subject_id, 2);
            assert!(lab_anchor::anchored_by(&anchor) == USER, 3);
            assert!(lab_anchor::anchored_epoch(&anchor) == 0, 4);

            transfer::public_transfer(anchor, USER);
            lab_anchor::destroy_test_lab_credential_cap(credential);
            lab_anchor::destroy_test_config(config);
        };

        ts::end(scenario);
    }

    #[test]
    fun test_anchor_entry_requires_lab_credential_and_transfers_to_sender() {
        let mut scenario = ts::begin(USER);

        ts::next_tx(&mut scenario, USER);
        {
            let credential = lab_anchor::new_test_lab_credential_cap(LAB_ID, ts::ctx(&mut scenario));
            let config = lab_anchor::new_test_config(false, ts::ctx(&mut scenario));
            lab_anchor::anchor(
                &credential,
                &config,
                valid_hash(),
                b"subject-001",
                ts::ctx(&mut scenario),
            );
            lab_anchor::destroy_test_lab_credential_cap(credential);
            lab_anchor::destroy_test_config(config);
        };

        ts::next_tx(&mut scenario, USER);
        {
            let expected_hash = valid_hash();
            let expected_subject = b"subject-001";
            let anchor = ts::take_from_sender<Anchor>(&scenario);
            assert!(lab_anchor::payload_hash(&anchor) == &expected_hash, 0);
            assert!(lab_anchor::subject_id(&anchor) == &expected_subject, 1);
            ts::return_to_sender(&scenario, anchor);
        };

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = 14, location = lab_anchor)]
    fun test_anchor_rejects_paused_config() {
        let mut scenario = ts::begin(USER);

        ts::next_tx(&mut scenario, USER);
        {
            let credential = lab_anchor::new_test_lab_credential_cap(LAB_ID, ts::ctx(&mut scenario));
            let config = lab_anchor::new_test_config(true, ts::ctx(&mut scenario));
            lab_anchor::anchor(
                &credential,
                &config,
                valid_hash(),
                b"subject-001",
                ts::ctx(&mut scenario),
            );
            lab_anchor::destroy_test_lab_credential_cap(credential);
            lab_anchor::destroy_test_config(config);
        };

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = 0, location = lab_anchor)]
    fun test_anchor_rejects_31_byte_hash() {
        let mut scenario = ts::begin(USER);

        ts::next_tx(&mut scenario, USER);
        {
            let credential = lab_anchor::new_test_lab_credential_cap(LAB_ID, ts::ctx(&mut scenario));
            let config = lab_anchor::new_test_config(false, ts::ctx(&mut scenario));
            let mut hash = valid_hash();
            vector::pop_back(&mut hash);
            lab_anchor::anchor(&credential, &config, hash, b"subject-001", ts::ctx(&mut scenario));
            lab_anchor::destroy_test_lab_credential_cap(credential);
            lab_anchor::destroy_test_config(config);
        };

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = 1, location = lab_anchor)]
    fun test_anchor_rejects_empty_subject_id() {
        let mut scenario = ts::begin(USER);

        ts::next_tx(&mut scenario, USER);
        {
            let credential = lab_anchor::new_test_lab_credential_cap(LAB_ID, ts::ctx(&mut scenario));
            let config = lab_anchor::new_test_config(false, ts::ctx(&mut scenario));
            lab_anchor::anchor(&credential, &config, valid_hash(), vector[], ts::ctx(&mut scenario));
            lab_anchor::destroy_test_lab_credential_cap(credential);
            lab_anchor::destroy_test_config(config);
        };

        ts::end(scenario);
    }

    #[test]
    fun test_create_canonical_lab_anchor_records_lab_attestation_metadata_without_phi() {
        let mut scenario = ts::begin(USER);

        ts::next_tx(&mut scenario, USER);
        {
            let credential = lab_anchor::new_test_lab_credential_cap(LAB_ID, ts::ctx(&mut scenario));
            let config = lab_anchor::new_test_config(false, ts::ctx(&mut scenario));
            let payload_hash = valid_hash();
            let subject_id = b"subject-001";
            let loinc_code = b"718-7";
            let lab_signature_hash = valid_hash();
            let anchor = lab_anchor::create_canonical_lab_anchor(
                &credential,
                &config,
                payload_hash,
                subject_id,
                loinc_code,
                LAB_ID,
                lab_signature_hash,
                ts::ctx(&mut scenario),
            );

            assert!(lab_anchor::canonical_payload_hash(&anchor) == &payload_hash, 0);
            assert!(lab_anchor::canonical_subject_id(&anchor) == &subject_id, 1);
            assert!(lab_anchor::canonical_loinc_code(&anchor) == &loinc_code, 2);
            assert!(lab_anchor::canonical_lab_id(&anchor) == &LAB_ID, 3);
            assert!(lab_anchor::canonical_lab_signature_hash(&anchor) == &lab_signature_hash, 4);
            assert!(lab_anchor::canonical_anchored_by(&anchor) == USER, 5);

            transfer::public_transfer(anchor, USER);
            lab_anchor::destroy_test_lab_credential_cap(credential);
            lab_anchor::destroy_test_config(config);
        };

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = 15, location = lab_anchor)]
    fun test_canonical_lab_anchor_rejects_lab_credential_mismatch() {
        let mut scenario = ts::begin(USER);

        ts::next_tx(&mut scenario, USER);
        {
            let credential = lab_anchor::new_test_lab_credential_cap(b"lab-a", ts::ctx(&mut scenario));
            let config = lab_anchor::new_test_config(false, ts::ctx(&mut scenario));
            lab_anchor::anchor_canonical_lab_result(
                &credential,
                &config,
                valid_hash(),
                b"subject-001",
                b"718-7",
                b"lab-b",
                valid_hash(),
                ts::ctx(&mut scenario),
            );
            lab_anchor::destroy_test_lab_credential_cap(credential);
            lab_anchor::destroy_test_config(config);
        };

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = 2, location = lab_anchor)]
    fun test_canonical_lab_anchor_rejects_empty_loinc_code() {
        let mut scenario = ts::begin(USER);

        ts::next_tx(&mut scenario, USER);
        {
            let credential = lab_anchor::new_test_lab_credential_cap(LAB_ID, ts::ctx(&mut scenario));
            let config = lab_anchor::new_test_config(false, ts::ctx(&mut scenario));
            lab_anchor::anchor_canonical_lab_result(
                &credential,
                &config,
                valid_hash(),
                b"subject-001",
                vector[],
                LAB_ID,
                valid_hash(),
                ts::ctx(&mut scenario),
            );
            lab_anchor::destroy_test_lab_credential_cap(credential);
            lab_anchor::destroy_test_config(config);
        };

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = 4, location = lab_anchor)]
    fun test_canonical_lab_anchor_rejects_invalid_lab_signature_hash() {
        let mut scenario = ts::begin(USER);

        ts::next_tx(&mut scenario, USER);
        {
            let credential = lab_anchor::new_test_lab_credential_cap(LAB_ID, ts::ctx(&mut scenario));
            let config = lab_anchor::new_test_config(false, ts::ctx(&mut scenario));
            let mut signature_hash = valid_hash();
            vector::pop_back(&mut signature_hash);
            lab_anchor::anchor_canonical_lab_result(
                &credential,
                &config,
                valid_hash(),
                b"subject-001",
                b"718-7",
                LAB_ID,
                signature_hash,
                ts::ctx(&mut scenario),
            );
            lab_anchor::destroy_test_lab_credential_cap(credential);
            lab_anchor::destroy_test_config(config);
        };

        ts::end(scenario);
    }

    #[test]
    fun test_create_encrypted_canonical_lab_anchor_records_offchain_refs_without_phi() {
        let mut scenario = ts::begin(USER);

        ts::next_tx(&mut scenario, USER);
        {
            let credential = lab_anchor::new_test_lab_credential_cap(LAB_ID, ts::ctx(&mut scenario));
            let config = lab_anchor::new_test_config(false, ts::ctx(&mut scenario));
            let payload_hash = valid_hash();
            let encrypted_object_hash = valid_hash();
            let subject_id = b"subject-001";
            let loinc_code = b"718-7";
            let lab_signature_hash = valid_hash();
            let walrus_blob_id = b"walrus-blob-001";
            let walrus_checksum = valid_hash();
            let content_type = string::utf8(b"application/fhir+json");
            let anchor = lab_anchor::create_encrypted_canonical_lab_anchor(
                &credential,
                &config,
                payload_hash,
                encrypted_object_hash,
                subject_id,
                loinc_code,
                LAB_ID,
                lab_signature_hash,
                walrus_blob_id,
                non_zero_id(),
                5,
                2048,
                walrus_checksum,
                content_type,
                non_zero_id(),
                non_zero_id(),
                1,
                ts::ctx(&mut scenario),
            );
            let walrus = lab_anchor::encrypted_canonical_walrus(&anchor);
            let seal = lab_anchor::encrypted_canonical_seal(&anchor);

            assert!(lab_anchor::encrypted_canonical_payload_hash(&anchor) == &payload_hash, 0);
            assert!(
                lab_anchor::encrypted_canonical_encrypted_object_hash(&anchor)
                    == &encrypted_object_hash,
                1,
            );
            assert!(lab_anchor::encrypted_canonical_subject_id(&anchor) == &subject_id, 2);
            assert!(lab_anchor::encrypted_canonical_loinc_code(&anchor) == &loinc_code, 3);
            assert!(lab_anchor::encrypted_canonical_lab_id(&anchor) == &LAB_ID, 4);
            assert!(
                lab_anchor::encrypted_canonical_lab_signature_hash(&anchor) == &lab_signature_hash,
                5,
            );
            assert!(lab_anchor::walrus_blob_id(walrus) == &walrus_blob_id, 6);
            assert!(lab_anchor::walrus_size_bytes(walrus) == 2048, 7);
            assert!(lab_anchor::walrus_checksum(walrus) == &walrus_checksum, 8);
            assert!(lab_anchor::seal_threshold(seal) == 1, 9);
            assert!(lab_anchor::encrypted_canonical_anchored_by(&anchor) == USER, 10);

            transfer::public_transfer(anchor, USER);
            lab_anchor::destroy_test_lab_credential_cap(credential);
            lab_anchor::destroy_test_config(config);
        };

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = 13, location = lab_anchor)]
    fun test_encrypted_canonical_lab_anchor_rejects_invalid_encrypted_object_hash() {
        let mut scenario = ts::begin(USER);

        ts::next_tx(&mut scenario, USER);
        {
            let credential = lab_anchor::new_test_lab_credential_cap(LAB_ID, ts::ctx(&mut scenario));
            let config = lab_anchor::new_test_config(false, ts::ctx(&mut scenario));
            let mut encrypted_object_hash = valid_hash();
            vector::pop_back(&mut encrypted_object_hash);
            lab_anchor::anchor_encrypted_canonical_lab_result(
                &credential,
                &config,
                valid_hash(),
                encrypted_object_hash,
                b"subject-001",
                b"718-7",
                LAB_ID,
                valid_hash(),
                b"walrus-blob-001",
                non_zero_id(),
                5,
                2048,
                valid_hash(),
                string::utf8(b"application/fhir+json"),
                non_zero_id(),
                non_zero_id(),
                1,
                ts::ctx(&mut scenario),
            );
            lab_anchor::destroy_test_lab_credential_cap(credential);
            lab_anchor::destroy_test_config(config);
        };

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = 5, location = lab_anchor)]
    fun test_encrypted_canonical_lab_anchor_rejects_empty_walrus_blob_id() {
        let mut scenario = ts::begin(USER);

        ts::next_tx(&mut scenario, USER);
        {
            let credential = lab_anchor::new_test_lab_credential_cap(LAB_ID, ts::ctx(&mut scenario));
            let config = lab_anchor::new_test_config(false, ts::ctx(&mut scenario));
            lab_anchor::anchor_encrypted_canonical_lab_result(
                &credential,
                &config,
                valid_hash(),
                valid_hash(),
                b"subject-001",
                b"718-7",
                LAB_ID,
                valid_hash(),
                vector[],
                non_zero_id(),
                5,
                2048,
                valid_hash(),
                string::utf8(b"application/fhir+json"),
                non_zero_id(),
                non_zero_id(),
                1,
                ts::ctx(&mut scenario),
            );
            lab_anchor::destroy_test_lab_credential_cap(credential);
            lab_anchor::destroy_test_config(config);
        };

        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = 12, location = lab_anchor)]
    fun test_encrypted_canonical_lab_anchor_rejects_zero_seal_threshold() {
        let mut scenario = ts::begin(USER);

        ts::next_tx(&mut scenario, USER);
        {
            let credential = lab_anchor::new_test_lab_credential_cap(LAB_ID, ts::ctx(&mut scenario));
            let config = lab_anchor::new_test_config(false, ts::ctx(&mut scenario));
            lab_anchor::anchor_encrypted_canonical_lab_result(
                &credential,
                &config,
                valid_hash(),
                valid_hash(),
                b"subject-001",
                b"718-7",
                LAB_ID,
                valid_hash(),
                b"walrus-blob-001",
                non_zero_id(),
                5,
                2048,
                valid_hash(),
                string::utf8(b"application/fhir+json"),
                non_zero_id(),
                non_zero_id(),
                0,
                ts::ctx(&mut scenario),
            );
            lab_anchor::destroy_test_lab_credential_cap(credential);
            lab_anchor::destroy_test_config(config);
        };

        ts::end(scenario);
    }

    #[test]
    fun test_admin_can_pause_and_unpause_config() {
        let mut scenario = ts::begin(USER);

        ts::next_tx(&mut scenario, USER);
        {
            let admin = lab_anchor::new_test_admin_cap(ts::ctx(&mut scenario));
            let mut config = lab_anchor::new_test_config(false, ts::ctx(&mut scenario));
            lab_anchor::pause(&admin, &mut config, ts::ctx(&mut scenario));
            assert!(lab_anchor::lab_anchor_config_paused(&config), 0);
            lab_anchor::unpause(&admin, &mut config, ts::ctx(&mut scenario));
            assert!(!lab_anchor::lab_anchor_config_paused(&config), 1);
            lab_anchor::destroy_test_admin_cap(admin);
            lab_anchor::destroy_test_config(config);
        };

        ts::end(scenario);
    }
}
