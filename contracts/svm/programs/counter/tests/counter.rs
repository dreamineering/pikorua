#![cfg(feature = "test-sbf")]

use {
    anchor_lang::{
        error::ErrorCode as AnchorError, AccountDeserialize, InstructionData, ToAccountMetas,
    },
    counter::{Counter, COUNTER_SEED},
    mollusk_svm::{program::keyed_account_for_system_program, result::Check, Mollusk},
    solana_sdk::{
        account::Account, instruction::Instruction, program_error::ProgramError, pubkey::Pubkey,
        system_program,
    },
};

const WALLET_LAMPORTS: u64 = 10_000_000_000;

fn mollusk() -> Mollusk {
    Mollusk::new(&counter::id(), "counter")
}

fn wallet() -> Account {
    Account::new(WALLET_LAMPORTS, 0, &system_program::id())
}

fn counter_address(authority: &Pubkey) -> Pubkey {
    Pubkey::find_program_address(&[COUNTER_SEED, authority.as_ref()], &counter::id()).0
}

fn initialize_ix(authority: Pubkey) -> Instruction {
    Instruction::new_with_bytes(
        counter::id(),
        &counter::instruction::Initialize {}.data(),
        counter::accounts::Initialize {
            counter: counter_address(&authority),
            authority,
            system_program: system_program::id(),
        }
        .to_account_metas(None),
    )
}

fn increment_ix(counter: Pubkey, authority: Pubkey) -> Instruction {
    Instruction::new_with_bytes(
        counter::id(),
        &counter::instruction::Increment {}.data(),
        counter::accounts::Increment { counter, authority }.to_account_metas(None),
    )
}

fn read_counter(account: &Account) -> Counter {
    Counter::try_deserialize(&mut account.data.as_slice()).expect("counter account")
}

fn initialized(mollusk: &Mollusk, authority: Pubkey) -> (Pubkey, Account) {
    let address = counter_address(&authority);
    let result = mollusk.process_and_validate_instruction(
        &initialize_ix(authority),
        &[
            (address, Account::default()),
            (authority, wallet()),
            keyed_account_for_system_program(),
        ],
        &[Check::success()],
    );
    let account = result
        .get_account(&address)
        .expect("counter written")
        .clone();
    (address, account)
}

#[test]
fn initialize_starts_at_zero_owned_by_the_caller() {
    let mollusk = mollusk();
    let alice = Pubkey::new_unique();

    let (_, account) = initialized(&mollusk, alice);

    assert_eq!(account.owner, counter::id());
    let counter = read_counter(&account);
    assert_eq!(counter.count, 0);
    assert_eq!(counter.authority, alice);
}

#[test]
fn increment_adds_one_each_time() {
    let mollusk = mollusk();
    let alice = Pubkey::new_unique();
    let (address, mut account) = initialized(&mollusk, alice);

    for expected in 1..=3 {
        let result = mollusk.process_and_validate_instruction(
            &increment_ix(address, alice),
            &[(address, account), (alice, wallet())],
            &[Check::success()],
        );
        account = result.get_account(&address).expect("counter").clone();
        assert_eq!(read_counter(&account).count, expected);
    }
}

#[test]
fn a_stranger_cannot_increment_someone_elses_counter() {
    let mollusk = mollusk();
    let alice = Pubkey::new_unique();
    let mallory = Pubkey::new_unique();
    let (address, account) = initialized(&mollusk, alice);

    mollusk.process_and_validate_instruction(
        &increment_ix(address, mallory),
        &[(address, account), (mallory, wallet())],
        &[Check::err(ProgramError::Custom(
            AnchorError::ConstraintSeeds as u32,
        ))],
    );
}

#[test]
fn a_counter_cannot_be_initialized_twice() {
    let mollusk = mollusk();
    let alice = Pubkey::new_unique();
    let (address, account) = initialized(&mollusk, alice);

    let result = mollusk.process_instruction(
        &initialize_ix(alice),
        &[
            (address, account),
            (alice, wallet()),
            keyed_account_for_system_program(),
        ],
    );

    assert!(result.program_result.is_err());
}
