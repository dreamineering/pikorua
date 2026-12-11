/// VITAE C1 lab result hash anchor.
///
/// Stores and emits only metadata proof fields. Raw lab values, patient names,
/// DOBs, PDFs, FHIR resources, Seal ciphertext/key material, and other PHI must
/// stay off-chain.
module lab_anchor::lab_anchor {
    use std::string::{Self, String};
    use sui::event;

    const E_INVALID_HASH_LENGTH: u64 = 0;
    const E_EMPTY_SUBJECT_ID: u64 = 1;
    const E_EMPTY_LOINC_CODE: u64 = 2;
    const E_EMPTY_LAB_ID: u64 = 3;
    const E_INVALID_LAB_SIGNATURE_HASH_LENGTH: u64 = 4;
    const E_EMPTY_WALRUS_BLOB_ID: u64 = 5;
    const E_EMPTY_WALRUS_BLOB_OBJECT_ID: u64 = 6;
    const E_ZERO_WALRUS_SIZE_BYTES: u64 = 7;
    const E_INVALID_WALRUS_CHECKSUM_LENGTH: u64 = 8;
    const E_EMPTY_WALRUS_CONTENT_TYPE: u64 = 9;
    const E_EMPTY_SEAL_PACKAGE_ID: u64 = 10;
    const E_EMPTY_SEAL_POLICY_ID: u64 = 11;
    const E_ZERO_SEAL_THRESHOLD: u64 = 12;
    const E_INVALID_ENCRYPTED_OBJECT_HASH_LENGTH: u64 = 13;
    const E_PAUSED: u64 = 14;
    const E_LAB_CREDENTIAL_MISMATCH: u64 = 15;

    const VERSION: u8 = 1;
    const SHA256_LENGTH: u64 = 32;

    public struct AdminCap has key {
        id: UID,
    }

    public struct LabCredentialCap has key {
        id: UID,
        lab_id: vector<u8>,
    }

    public struct LabAnchorConfig has key {
        id: UID,
        version: u8,
        paused: bool,
    }

    public struct LabAnchorConfigCreated has copy, drop {
        version: u8,
        config_id: ID,
        admin: address,
    }

    public struct LabCredentialGranted has copy, drop {
        version: u8,
        credential_id: ID,
        lab_id: vector<u8>,
        recipient: address,
        granted_by: address,
    }

    public struct LabAnchorPaused has copy, drop {
        version: u8,
        config_id: ID,
        admin: address,
    }

    public struct LabAnchorUnpaused has copy, drop {
        version: u8,
        config_id: ID,
        admin: address,
    }

    public struct Anchor has key, store {
        id: UID,
        payload_hash: vector<u8>,
        subject_id: vector<u8>,
        anchored_epoch: u64,
        anchored_by: address,
    }

    public struct AnchorCreated has copy, drop {
        version: u8,
        anchor_id: ID,
        payload_hash: vector<u8>,
        subject_id: vector<u8>,
        anchored_epoch: u64,
        anchored_by: address,
    }

    public struct CanonicalLabAnchor has key, store {
        id: UID,
        payload_hash: vector<u8>,
        subject_id: vector<u8>,
        loinc_code: vector<u8>,
        lab_id: vector<u8>,
        lab_signature_hash: vector<u8>,
        anchored_epoch: u64,
        anchored_by: address,
    }

    public struct CanonicalLabAnchorCreated has copy, drop {
        version: u8,
        anchor_id: ID,
        payload_hash: vector<u8>,
        subject_id: vector<u8>,
        loinc_code: vector<u8>,
        lab_id: vector<u8>,
        lab_signature_hash: vector<u8>,
        anchored_epoch: u64,
        anchored_by: address,
    }

    public struct WalrusBlobRef has copy, drop, store {
        blob_id: vector<u8>,
        blob_object_id: ID,
        epoch: u64,
        size_bytes: u64,
        checksum: vector<u8>,
        content_type: String,
    }

    public struct SealKeyRef has copy, drop, store {
        package_id: ID,
        policy_id: ID,
        threshold: u8,
    }

    public struct EncryptedCanonicalLabAnchor has key, store {
        id: UID,
        payload_hash: vector<u8>,
        encrypted_object_hash: vector<u8>,
        subject_id: vector<u8>,
        loinc_code: vector<u8>,
        lab_id: vector<u8>,
        lab_signature_hash: vector<u8>,
        walrus: WalrusBlobRef,
        seal: SealKeyRef,
        anchored_epoch: u64,
        anchored_by: address,
    }

    public struct EncryptedCanonicalLabAnchorCreated has copy, drop {
        version: u8,
        anchor_id: ID,
        payload_hash: vector<u8>,
        encrypted_object_hash: vector<u8>,
        subject_id: vector<u8>,
        loinc_code: vector<u8>,
        lab_id: vector<u8>,
        lab_signature_hash: vector<u8>,
        walrus: WalrusBlobRef,
        seal: SealKeyRef,
        anchored_epoch: u64,
        anchored_by: address,
    }

    fun init(ctx: &mut TxContext) {
        let sender = tx_context::sender(ctx);
        let admin = AdminCap { id: object::new(ctx) };
        let config = LabAnchorConfig {
            id: object::new(ctx),
            version: VERSION,
            paused: false,
        };
        let config_id = object::id(&config);

        transfer::share_object(config);
        transfer::transfer(admin, sender);
        event::emit(LabAnchorConfigCreated {
            version: VERSION,
            config_id,
            admin: sender,
        });
    }

    #[allow(lint(public_entry))]
    public entry fun grant_lab_credential(
        _admin: &AdminCap,
        recipient: address,
        lab_id: vector<u8>,
        ctx: &mut TxContext,
    ) {
        assert!(!vector::is_empty(&lab_id), E_EMPTY_LAB_ID);

        let credential = LabCredentialCap {
            id: object::new(ctx),
            lab_id,
        };
        let credential_id = object::id(&credential);
        let granted_by = tx_context::sender(ctx);

        event::emit(LabCredentialGranted {
            version: VERSION,
            credential_id,
            lab_id: credential.lab_id,
            recipient,
            granted_by,
        });
        transfer::transfer(credential, recipient);
    }

    #[allow(lint(public_entry))]
    public entry fun pause(
        _admin: &AdminCap,
        config: &mut LabAnchorConfig,
        ctx: &mut TxContext,
    ) {
        config.paused = true;
        event::emit(LabAnchorPaused {
            version: config.version,
            config_id: object::id(config),
            admin: tx_context::sender(ctx),
        });
    }

    #[allow(lint(public_entry))]
    public entry fun unpause(
        _admin: &AdminCap,
        config: &mut LabAnchorConfig,
        ctx: &mut TxContext,
    ) {
        config.paused = false;
        event::emit(LabAnchorUnpaused {
            version: config.version,
            config_id: object::id(config),
            admin: tx_context::sender(ctx),
        });
    }

    #[allow(lint(public_entry))]
    public entry fun anchor(
        credential: &LabCredentialCap,
        config: &LabAnchorConfig,
        payload_hash: vector<u8>,
        subject_id: vector<u8>,
        ctx: &mut TxContext,
    ) {
        let anchor = create_anchor(credential, config, payload_hash, subject_id, ctx);
        transfer::public_transfer(anchor, tx_context::sender(ctx));
    }

    public fun create_anchor(
        _credential: &LabCredentialCap,
        config: &LabAnchorConfig,
        payload_hash: vector<u8>,
        subject_id: vector<u8>,
        ctx: &mut TxContext,
    ): Anchor {
        assert_not_paused(config);
        assert!(vector::length(&payload_hash) == SHA256_LENGTH, E_INVALID_HASH_LENGTH);
        assert!(!vector::is_empty(&subject_id), E_EMPTY_SUBJECT_ID);

        let sender = tx_context::sender(ctx);
        let epoch = tx_context::epoch(ctx);
        let anchor = Anchor {
            id: object::new(ctx),
            payload_hash,
            subject_id,
            anchored_epoch: epoch,
            anchored_by: sender,
        };
        let anchor_id = object::id(&anchor);

        event::emit(AnchorCreated {
            version: VERSION,
            anchor_id,
            payload_hash: anchor.payload_hash,
            subject_id: anchor.subject_id,
            anchored_epoch: epoch,
            anchored_by: sender,
        });

        anchor
    }

    #[allow(lint(public_entry))]
    public entry fun anchor_encrypted_canonical_lab_result(
        credential: &LabCredentialCap,
        config: &LabAnchorConfig,
        payload_hash: vector<u8>,
        encrypted_object_hash: vector<u8>,
        subject_id: vector<u8>,
        loinc_code: vector<u8>,
        lab_id: vector<u8>,
        lab_signature_hash: vector<u8>,
        walrus_blob_id: vector<u8>,
        walrus_blob_object_id: ID,
        walrus_epoch: u64,
        walrus_size_bytes: u64,
        walrus_checksum: vector<u8>,
        walrus_content_type: String,
        seal_package_id: ID,
        seal_policy_id: ID,
        seal_threshold: u8,
        ctx: &mut TxContext,
    ) {
        let anchor = create_encrypted_canonical_lab_anchor(
            credential,
            config,
            payload_hash,
            encrypted_object_hash,
            subject_id,
            loinc_code,
            lab_id,
            lab_signature_hash,
            walrus_blob_id,
            walrus_blob_object_id,
            walrus_epoch,
            walrus_size_bytes,
            walrus_checksum,
            walrus_content_type,
            seal_package_id,
            seal_policy_id,
            seal_threshold,
            ctx,
        );
        transfer::public_transfer(anchor, tx_context::sender(ctx));
    }

    public fun create_encrypted_canonical_lab_anchor(
        credential: &LabCredentialCap,
        config: &LabAnchorConfig,
        payload_hash: vector<u8>,
        encrypted_object_hash: vector<u8>,
        subject_id: vector<u8>,
        loinc_code: vector<u8>,
        lab_id: vector<u8>,
        lab_signature_hash: vector<u8>,
        walrus_blob_id: vector<u8>,
        walrus_blob_object_id: ID,
        walrus_epoch: u64,
        walrus_size_bytes: u64,
        walrus_checksum: vector<u8>,
        walrus_content_type: String,
        seal_package_id: ID,
        seal_policy_id: ID,
        seal_threshold: u8,
        ctx: &mut TxContext,
    ): EncryptedCanonicalLabAnchor {
        assert_not_paused(config);
        assert!(credential.lab_id == lab_id, E_LAB_CREDENTIAL_MISMATCH);
        assert!(vector::length(&payload_hash) == SHA256_LENGTH, E_INVALID_HASH_LENGTH);
        assert!(
            vector::length(&encrypted_object_hash) == SHA256_LENGTH,
            E_INVALID_ENCRYPTED_OBJECT_HASH_LENGTH,
        );
        assert!(!vector::is_empty(&subject_id), E_EMPTY_SUBJECT_ID);
        assert!(!vector::is_empty(&loinc_code), E_EMPTY_LOINC_CODE);
        assert!(!vector::is_empty(&lab_id), E_EMPTY_LAB_ID);
        assert!(
            vector::length(&lab_signature_hash) == SHA256_LENGTH,
            E_INVALID_LAB_SIGNATURE_HASH_LENGTH,
        );
        assert!(!vector::is_empty(&walrus_blob_id), E_EMPTY_WALRUS_BLOB_ID);
        assert!(
            walrus_blob_object_id != object::id_from_address(@0x0),
            E_EMPTY_WALRUS_BLOB_OBJECT_ID,
        );
        assert!(walrus_size_bytes > 0, E_ZERO_WALRUS_SIZE_BYTES);
        assert!(
            vector::length(&walrus_checksum) == SHA256_LENGTH,
            E_INVALID_WALRUS_CHECKSUM_LENGTH,
        );
        assert!(
            !vector::is_empty(string::as_bytes(&walrus_content_type)),
            E_EMPTY_WALRUS_CONTENT_TYPE,
        );
        assert!(seal_package_id != object::id_from_address(@0x0), E_EMPTY_SEAL_PACKAGE_ID);
        assert!(seal_policy_id != object::id_from_address(@0x0), E_EMPTY_SEAL_POLICY_ID);
        assert!(seal_threshold > 0, E_ZERO_SEAL_THRESHOLD);

        let sender = tx_context::sender(ctx);
        let epoch = tx_context::epoch(ctx);
        let walrus = WalrusBlobRef {
            blob_id: walrus_blob_id,
            blob_object_id: walrus_blob_object_id,
            epoch: walrus_epoch,
            size_bytes: walrus_size_bytes,
            checksum: walrus_checksum,
            content_type: walrus_content_type,
        };
        let seal = SealKeyRef {
            package_id: seal_package_id,
            policy_id: seal_policy_id,
            threshold: seal_threshold,
        };
        let anchor = EncryptedCanonicalLabAnchor {
            id: object::new(ctx),
            payload_hash,
            encrypted_object_hash,
            subject_id,
            loinc_code,
            lab_id,
            lab_signature_hash,
            walrus,
            seal,
            anchored_epoch: epoch,
            anchored_by: sender,
        };
        let anchor_id = object::id(&anchor);

        event::emit(EncryptedCanonicalLabAnchorCreated {
            version: VERSION,
            anchor_id,
            payload_hash: anchor.payload_hash,
            encrypted_object_hash: anchor.encrypted_object_hash,
            subject_id: anchor.subject_id,
            loinc_code: anchor.loinc_code,
            lab_id: anchor.lab_id,
            lab_signature_hash: anchor.lab_signature_hash,
            walrus: anchor.walrus,
            seal: anchor.seal,
            anchored_epoch: epoch,
            anchored_by: sender,
        });

        anchor
    }

    #[allow(lint(public_entry))]
    public entry fun anchor_canonical_lab_result(
        credential: &LabCredentialCap,
        config: &LabAnchorConfig,
        payload_hash: vector<u8>,
        subject_id: vector<u8>,
        loinc_code: vector<u8>,
        lab_id: vector<u8>,
        lab_signature_hash: vector<u8>,
        ctx: &mut TxContext,
    ) {
        let anchor = create_canonical_lab_anchor(
            credential,
            config,
            payload_hash,
            subject_id,
            loinc_code,
            lab_id,
            lab_signature_hash,
            ctx,
        );
        transfer::public_transfer(anchor, tx_context::sender(ctx));
    }

    public fun create_canonical_lab_anchor(
        credential: &LabCredentialCap,
        config: &LabAnchorConfig,
        payload_hash: vector<u8>,
        subject_id: vector<u8>,
        loinc_code: vector<u8>,
        lab_id: vector<u8>,
        lab_signature_hash: vector<u8>,
        ctx: &mut TxContext,
    ): CanonicalLabAnchor {
        assert_not_paused(config);
        assert!(credential.lab_id == lab_id, E_LAB_CREDENTIAL_MISMATCH);
        assert!(vector::length(&payload_hash) == SHA256_LENGTH, E_INVALID_HASH_LENGTH);
        assert!(!vector::is_empty(&subject_id), E_EMPTY_SUBJECT_ID);
        assert!(!vector::is_empty(&loinc_code), E_EMPTY_LOINC_CODE);
        assert!(!vector::is_empty(&lab_id), E_EMPTY_LAB_ID);
        assert!(
            vector::length(&lab_signature_hash) == SHA256_LENGTH,
            E_INVALID_LAB_SIGNATURE_HASH_LENGTH,
        );

        let sender = tx_context::sender(ctx);
        let epoch = tx_context::epoch(ctx);
        let anchor = CanonicalLabAnchor {
            id: object::new(ctx),
            payload_hash,
            subject_id,
            loinc_code,
            lab_id,
            lab_signature_hash,
            anchored_epoch: epoch,
            anchored_by: sender,
        };
        let anchor_id = object::id(&anchor);

        event::emit(CanonicalLabAnchorCreated {
            version: VERSION,
            anchor_id,
            payload_hash: anchor.payload_hash,
            subject_id: anchor.subject_id,
            loinc_code: anchor.loinc_code,
            lab_id: anchor.lab_id,
            lab_signature_hash: anchor.lab_signature_hash,
            anchored_epoch: epoch,
            anchored_by: sender,
        });

        anchor
    }

    fun assert_not_paused(config: &LabAnchorConfig) {
        assert!(!config.paused, E_PAUSED);
    }

    #[test_only]
    public fun new_test_admin_cap(ctx: &mut TxContext): AdminCap {
        AdminCap { id: object::new(ctx) }
    }

    #[test_only]
    public fun new_test_lab_credential_cap(lab_id: vector<u8>, ctx: &mut TxContext): LabCredentialCap {
        assert!(!vector::is_empty(&lab_id), E_EMPTY_LAB_ID);
        LabCredentialCap { id: object::new(ctx), lab_id }
    }

    #[test_only]
    public fun new_test_config(paused: bool, ctx: &mut TxContext): LabAnchorConfig {
        LabAnchorConfig {
            id: object::new(ctx),
            version: VERSION,
            paused,
        }
    }

    #[test_only]
    public fun destroy_test_admin_cap(admin: AdminCap) {
        let AdminCap { id } = admin;
        object::delete(id);
    }

    #[test_only]
    public fun destroy_test_lab_credential_cap(credential: LabCredentialCap) {
        let LabCredentialCap { id, lab_id: _ } = credential;
        object::delete(id);
    }

    #[test_only]
    public fun destroy_test_config(config: LabAnchorConfig) {
        let LabAnchorConfig { id, version: _, paused: _ } = config;
        object::delete(id);
    }

    public fun admin_cap_id(admin: &AdminCap): ID {
        object::id(admin)
    }

    public fun lab_credential_cap_id(credential: &LabCredentialCap): ID {
        object::id(credential)
    }

    public fun lab_credential_lab_id(credential: &LabCredentialCap): &vector<u8> {
        &credential.lab_id
    }

    public fun lab_anchor_config_id(config: &LabAnchorConfig): ID {
        object::id(config)
    }

    public fun lab_anchor_config_version(config: &LabAnchorConfig): u8 {
        config.version
    }

    public fun lab_anchor_config_paused(config: &LabAnchorConfig): bool {
        config.paused
    }

    public fun anchor_id(anchor: &Anchor): ID {
        object::id(anchor)
    }

    public fun payload_hash(anchor: &Anchor): &vector<u8> {
        &anchor.payload_hash
    }

    public fun subject_id(anchor: &Anchor): &vector<u8> {
        &anchor.subject_id
    }

    public fun anchored_epoch(anchor: &Anchor): u64 {
        anchor.anchored_epoch
    }

    public fun anchored_by(anchor: &Anchor): address {
        anchor.anchored_by
    }

    public fun canonical_anchor_id(anchor: &CanonicalLabAnchor): ID {
        object::id(anchor)
    }

    public fun canonical_payload_hash(anchor: &CanonicalLabAnchor): &vector<u8> {
        &anchor.payload_hash
    }

    public fun canonical_subject_id(anchor: &CanonicalLabAnchor): &vector<u8> {
        &anchor.subject_id
    }

    public fun canonical_loinc_code(anchor: &CanonicalLabAnchor): &vector<u8> {
        &anchor.loinc_code
    }

    public fun canonical_lab_id(anchor: &CanonicalLabAnchor): &vector<u8> {
        &anchor.lab_id
    }

    public fun canonical_lab_signature_hash(anchor: &CanonicalLabAnchor): &vector<u8> {
        &anchor.lab_signature_hash
    }

    public fun canonical_anchored_epoch(anchor: &CanonicalLabAnchor): u64 {
        anchor.anchored_epoch
    }

    public fun canonical_anchored_by(anchor: &CanonicalLabAnchor): address {
        anchor.anchored_by
    }

    public fun encrypted_canonical_anchor_id(anchor: &EncryptedCanonicalLabAnchor): ID {
        object::id(anchor)
    }

    public fun encrypted_canonical_payload_hash(anchor: &EncryptedCanonicalLabAnchor): &vector<u8> {
        &anchor.payload_hash
    }

    public fun encrypted_canonical_encrypted_object_hash(
        anchor: &EncryptedCanonicalLabAnchor,
    ): &vector<u8> {
        &anchor.encrypted_object_hash
    }

    public fun encrypted_canonical_subject_id(anchor: &EncryptedCanonicalLabAnchor): &vector<u8> {
        &anchor.subject_id
    }

    public fun encrypted_canonical_loinc_code(anchor: &EncryptedCanonicalLabAnchor): &vector<u8> {
        &anchor.loinc_code
    }

    public fun encrypted_canonical_lab_id(anchor: &EncryptedCanonicalLabAnchor): &vector<u8> {
        &anchor.lab_id
    }

    public fun encrypted_canonical_lab_signature_hash(
        anchor: &EncryptedCanonicalLabAnchor,
    ): &vector<u8> {
        &anchor.lab_signature_hash
    }

    public fun encrypted_canonical_walrus(anchor: &EncryptedCanonicalLabAnchor): &WalrusBlobRef {
        &anchor.walrus
    }

    public fun encrypted_canonical_seal(anchor: &EncryptedCanonicalLabAnchor): &SealKeyRef {
        &anchor.seal
    }

    public fun encrypted_canonical_anchored_epoch(anchor: &EncryptedCanonicalLabAnchor): u64 {
        anchor.anchored_epoch
    }

    public fun encrypted_canonical_anchored_by(anchor: &EncryptedCanonicalLabAnchor): address {
        anchor.anchored_by
    }

    public fun walrus_blob_id(ref: &WalrusBlobRef): &vector<u8> {
        &ref.blob_id
    }

    public fun walrus_blob_object_id(ref: &WalrusBlobRef): ID {
        ref.blob_object_id
    }

    public fun walrus_epoch(ref: &WalrusBlobRef): u64 {
        ref.epoch
    }

    public fun walrus_size_bytes(ref: &WalrusBlobRef): u64 {
        ref.size_bytes
    }

    public fun walrus_checksum(ref: &WalrusBlobRef): &vector<u8> {
        &ref.checksum
    }

    public fun walrus_content_type(ref: &WalrusBlobRef): &String {
        &ref.content_type
    }

    public fun seal_package_id(ref: &SealKeyRef): ID {
        ref.package_id
    }

    public fun seal_policy_id(ref: &SealKeyRef): ID {
        ref.policy_id
    }

    public fun seal_threshold(ref: &SealKeyRef): u8 {
        ref.threshold
    }
}
