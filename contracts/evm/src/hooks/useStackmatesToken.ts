import { useReadContract, useWriteContract } from 'wagmi';

// This will be generated from contract compilation
const STACKMATES_TOKEN_ABI = [
  {
    inputs: [],
    name: 'name',
    outputs: [{ name: '', type: 'string' }],
    stateMutability: 'view',
    type: 'function',
  },
  {
    inputs: [],
    name: 'symbol',
    outputs: [{ name: '', type: 'string' }],
    stateMutability: 'view',
    type: 'function',
  },
  {
    inputs: [{ name: 'account', type: 'address' }],
    name: 'balanceOf',
    outputs: [{ name: '', type: 'uint256' }],
    stateMutability: 'view',
    type: 'function',
  },
  {
    inputs: [
      { name: 'to', type: 'address' },
      { name: 'amount', type: 'uint256' },
    ],
    name: 'transfer',
    outputs: [{ name: '', type: 'bool' }],
    stateMutability: 'nonpayable',
    type: 'function',
  },
] as const;

interface UseStackmatesTokenProps {
  contractAddress: `0x${string}`;
  userAddress?: `0x${string}`;
}

export function useStackmatesToken({
  contractAddress,
  userAddress,
}: UseStackmatesTokenProps) {
  // Read token name
  const { data: name } = useReadContract({
    address: contractAddress,
    abi: STACKMATES_TOKEN_ABI,
    functionName: 'name',
  });

  // Read token symbol
  const { data: symbol } = useReadContract({
    address: contractAddress,
    abi: STACKMATES_TOKEN_ABI,
    functionName: 'symbol',
  });

  // Read user balance
  const { data: balance, refetch: refetchBalance } = useReadContract({
    address: contractAddress,
    abi: STACKMATES_TOKEN_ABI,
    functionName: 'balanceOf',
    args: userAddress ? [userAddress] : undefined,
    query: { enabled: !!userAddress },
  });

  const { mutate, isPending: isTransferring } = useWriteContract();

  const transfer = (to: `0x${string}`, amount: bigint) =>
    mutate({
      address: contractAddress,
      abi: STACKMATES_TOKEN_ABI,
      functionName: 'transfer',
      args: [to, amount],
    });

  return {
    name,
    symbol,
    balance,
    refetchBalance,
    transfer,
    isTransferring,
  };
}
