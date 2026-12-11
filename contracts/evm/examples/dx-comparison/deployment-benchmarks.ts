/**
 * Blockchain Deployment Benchmarks
 * Real-world metrics for comparing blockchain developer experience
 */

export interface DeploymentMetrics {
  platform: string;
  setupTime: number; // minutes
  firstContractTime: number; // minutes
  testingTime: number; // minutes
  deploymentTime: number; // minutes
  totalTime: number; // minutes

  costs: {
    development: number; // USD
    testing: number; // USD
    deployment: number; // USD
    monthlyOperation: number; // USD
  };

  gasMetrics?: {
    simpleTransfer: number; // USD
    tokenDeploy: number; // USD
    defiSwap: number; // USD
  };

  performance: {
    blockTime: number; // milliseconds
    tps: number; // transactions per second
    finality: number; // milliseconds
  };
}

export const BLOCKCHAIN_METRICS: Record<string, DeploymentMetrics> = {
  // EVM Chains
  ethereum: {
    platform: 'Ethereum Mainnet',
    setupTime: 30,
    firstContractTime: 120,
    testingTime: 240,
    deploymentTime: 60,
    totalTime: 450,
    costs: {
      development: 0,
      testing: 50,
      deployment: 200,
      monthlyOperation: 500,
    },
    gasMetrics: {
      simpleTransfer: 15,
      tokenDeploy: 150,
      defiSwap: 50,
    },
    performance: {
      blockTime: 12000,
      tps: 15,
      finality: 78000, // 13 blocks * 12s
    },
  },

  polygon: {
    platform: 'Polygon PoS',
    setupTime: 30,
    firstContractTime: 120,
    testingTime: 240,
    deploymentTime: 30,
    totalTime: 420,
    costs: {
      development: 0,
      testing: 1,
      deployment: 5,
      monthlyOperation: 50,
    },
    gasMetrics: {
      simpleTransfer: 0.01,
      tokenDeploy: 1,
      defiSwap: 0.05,
    },
    performance: {
      blockTime: 2000,
      tps: 65000,
      finality: 128000, // checkpoint finality
    },
  },

  arbitrum: {
    platform: 'Arbitrum One',
    setupTime: 30,
    firstContractTime: 120,
    testingTime: 240,
    deploymentTime: 45,
    totalTime: 435,
    costs: {
      development: 0,
      testing: 5,
      deployment: 20,
      monthlyOperation: 100,
    },
    gasMetrics: {
      simpleTransfer: 0.5,
      tokenDeploy: 10,
      defiSwap: 2,
    },
    performance: {
      blockTime: 250,
      tps: 40000,
      finality: 60000, // ~1 minute
    },
  },

  base: {
    platform: 'Base',
    setupTime: 30,
    firstContractTime: 120,
    testingTime: 240,
    deploymentTime: 30,
    totalTime: 420,
    costs: {
      development: 0,
      testing: 1,
      deployment: 5,
      monthlyOperation: 25,
    },
    gasMetrics: {
      simpleTransfer: 0.01,
      tokenDeploy: 0.5,
      defiSwap: 0.1,
    },
    performance: {
      blockTime: 2000,
      tps: 30000,
      finality: 4000, // 2 blocks
    },
  },

  // Non-EVM Chains
  solana: {
    platform: 'Solana',
    setupTime: 120,
    firstContractTime: 480,
    testingTime: 480,
    deploymentTime: 120,
    totalTime: 1200,
    costs: {
      development: 0,
      testing: 1,
      deployment: 0.1,
      monthlyOperation: 50,
    },
    gasMetrics: {
      simpleTransfer: 0.00025,
      tokenDeploy: 0.05,
      defiSwap: 0.001,
    },
    performance: {
      blockTime: 400,
      tps: 65000,
      finality: 400,
    },
  },

  sui: {
    platform: 'Sui',
    setupTime: 60,
    firstContractTime: 360,
    testingTime: 360,
    deploymentTime: 60,
    totalTime: 840,
    costs: {
      development: 0,
      testing: 0.1,
      deployment: 0.05,
      monthlyOperation: 10,
    },
    gasMetrics: {
      simpleTransfer: 0.001,
      tokenDeploy: 0.01,
      defiSwap: 0.01,
    },
    performance: {
      blockTime: 300,
      tps: 100000,
      finality: 300,
    },
  },
};

export interface SafetyScore {
  platform: string;
  auditTools: number; // out of 10
  securityLibraries: number; // out of 10
  formalVerification: boolean;
  propertyTesting: boolean;
  commonVulnerabilities: string[];
  safetyRating: number; // out of 100
}

export const SAFETY_SCORES: Record<string, SafetyScore> = {
  evm: {
    platform: 'EVM Compatible',
    auditTools: 10,
    securityLibraries: 10,
    formalVerification: true,
    propertyTesting: true,
    commonVulnerabilities: [
      'Reentrancy',
      'Integer Overflow',
      'Access Control',
      'Front-running',
    ],
    safetyRating: 95,
  },

  solana: {
    platform: 'Solana',
    auditTools: 6,
    securityLibraries: 7,
    formalVerification: false,
    propertyTesting: false,
    commonVulnerabilities: [
      'Account Confusion',
      'Missing Signer Checks',
      'Integer Overflow',
      'PDA Validation',
    ],
    safetyRating: 75,
  },

  sui: {
    platform: 'Sui',
    auditTools: 7,
    securityLibraries: 8,
    formalVerification: true,
    propertyTesting: true,
    commonVulnerabilities: [
      'Object Capability Violations',
      'Type Confusion',
      'Resource Leaks',
    ],
    safetyRating: 85,
  },
};

export interface DeveloperExperience {
  platform: string;
  languageDifficulty: number; // 1-10 (1=easy)
  documentationQuality: number; // 1-10
  toolingMaturity: number; // 1-10
  communitySupport: number; // 1-10
  learningResources: number; // 1-10
  overallScore: number; // average
}

export const DX_SCORES: Record<string, DeveloperExperience> = {
  evm: {
    platform: 'EVM (Foundry)',
    languageDifficulty: 4,
    documentationQuality: 9,
    toolingMaturity: 10,
    communitySupport: 10,
    learningResources: 10,
    overallScore: 8.6,
  },

  evmHardhat: {
    platform: 'EVM (Hardhat)',
    languageDifficulty: 3,
    documentationQuality: 9,
    toolingMaturity: 9,
    communitySupport: 10,
    learningResources: 10,
    overallScore: 8.2,
  },

  solana: {
    platform: 'Solana (Anchor)',
    languageDifficulty: 8,
    documentationQuality: 7,
    toolingMaturity: 6,
    communitySupport: 7,
    learningResources: 7,
    overallScore: 7.0,
  },

  sui: {
    platform: 'Sui (Move)',
    languageDifficulty: 6,
    documentationQuality: 7,
    toolingMaturity: 6,
    communitySupport: 5,
    learningResources: 6,
    overallScore: 6.0,
  },
};

/**
 * Calculate time to production-ready deployment
 */
export function calculateTimeToProduction(
  platform: string,
  teamExperience: 'beginner' | 'intermediate' | 'expert',
): number {
  const base = BLOCKCHAIN_METRICS[platform]?.totalTime || 0;

  const multipliers = {
    beginner: 3,
    intermediate: 1.5,
    expert: 1,
  };

  return base * multipliers[teamExperience];
}

/**
 * Calculate total cost of ownership for 1 year
 */
export function calculateYearlyCost(
  platform: string,
  monthlyTransactions: number,
): number {
  const metrics = BLOCKCHAIN_METRICS[platform];
  if (!metrics) return 0;

  const deploymentCost = metrics.costs.deployment;
  const monthlyOperationCost = metrics.costs.monthlyOperation;
  const avgTxCost = metrics.gasMetrics?.simpleTransfer || 0;

  const yearlyTxCost = avgTxCost * monthlyTransactions * 12;
  const yearlyOperationCost = monthlyOperationCost * 12;

  return deploymentCost + yearlyOperationCost + yearlyTxCost;
}

/**
 * Get platform recommendation based on requirements
 */
export interface ProjectRequirements {
  maxDeploymentCost: number;
  maxTransactionCost: number;
  minTps: number;
  maxFinality: number; // milliseconds
  teamExperience: 'beginner' | 'intermediate' | 'expert';
  needsComposability: boolean;
  prioritizeSafety: boolean;
}

export function recommendPlatform(requirements: ProjectRequirements): string[] {
  const recommendations: string[] = [];

  Object.entries(BLOCKCHAIN_METRICS).forEach(([key, metrics]) => {
    const meetsDeploymentCost =
      metrics.costs.deployment <= requirements.maxDeploymentCost;
    const meetsTxCost =
      (metrics.gasMetrics?.simpleTransfer || 0) <=
      requirements.maxTransactionCost;
    const meetsTps = metrics.performance.tps >= requirements.minTps;
    const meetsFinality =
      metrics.performance.finality <= requirements.maxFinality;

    if (meetsDeploymentCost && meetsTxCost && meetsTps && meetsFinality) {
      // Additional checks
      if (
        requirements.needsComposability &&
        !key.includes('ethereum') &&
        !key.includes('polygon') &&
        !key.includes('arbitrum') &&
        !key.includes('base')
      ) {
        return; // Skip non-EVM for composability needs
      }

      if (requirements.prioritizeSafety && key === 'solana') {
        return; // Skip Solana if safety is top priority
      }

      recommendations.push(key);
    }
  });

  // Sort by overall cost efficiency
  recommendations.sort((a, b) => {
    const costA = calculateYearlyCost(a, 10000);
    const costB = calculateYearlyCost(b, 10000);
    return costA - costB;
  });

  return recommendations;
}

/**
 * Generate deployment script examples
 */
export function generateDeploymentExample(platform: string): string {
  const examples: Record<string, string> = {
    ethereum: `
# Foundry Deployment (Ethereum)
forge script script/Deploy.s.sol:DeployScript \\
  --rpc-url $ETH_RPC_URL \\
  --private-key $PRIVATE_KEY \\
  --broadcast \\
  --verify \\
  --etherscan-api-key $ETHERSCAN_API_KEY
`,

    polygon: `
# Foundry Deployment (Polygon)
forge script script/Deploy.s.sol:DeployScript \\
  --rpc-url $POLYGON_RPC_URL \\
  --private-key $PRIVATE_KEY \\
  --broadcast \\
  --verify \\
  --etherscan-api-key $POLYGONSCAN_API_KEY \\
  --legacy
`,

    arbitrum: `
# Foundry Deployment (Arbitrum)
forge script script/Deploy.s.sol:DeployScript \\
  --rpc-url $ARBITRUM_RPC_URL \\
  --private-key $PRIVATE_KEY \\
  --broadcast \\
  --verify \\
  --etherscan-api-key $ARBISCAN_API_KEY
`,

    base: `
# Foundry Deployment (Base)
forge script script/Deploy.s.sol:DeployScript \\
  --rpc-url $BASE_RPC_URL \\
  --private-key $PRIVATE_KEY \\
  --broadcast \\
  --verify \\
  --etherscan-api-key $BASESCAN_API_KEY
`,

    solana: `
# Anchor Deployment (Solana)
anchor build
anchor deploy --provider.cluster mainnet \\
  --provider.wallet ~/.config/solana/id.json
`,

    sui: `
# Sui Deployment
sui client publish --gas-budget 10000000
`,
  };

  return examples[platform] || 'No example available';
}
