#!/usr/bin/env tsx

/**
 * Blockchain DX Comparison CLI Tool
 * Compare developer experience across different blockchains
 */

import {
  BLOCKCHAIN_METRICS,
  DX_SCORES,
  SAFETY_SCORES,
  calculateTimeToProduction,
  calculateYearlyCost,
  generateDeploymentExample,
  recommendPlatform,
  type ProjectRequirements,
} from './deployment-benchmarks';

// ANSI color codes for better terminal output
const colors = {
  reset: '\x1b[0m',
  bright: '\x1b[1m',
  red: '\x1b[31m',
  green: '\x1b[32m',
  yellow: '\x1b[33m',
  blue: '\x1b[34m',
  magenta: '\x1b[35m',
  cyan: '\x1b[36m',
};

function formatCurrency(amount: number): string {
  return new Intl.NumberFormat('en-US', {
    style: 'currency',
    currency: 'USD',
    minimumFractionDigits: amount < 1 ? 4 : 2,
    maximumFractionDigits: amount < 1 ? 4 : 2,
  }).format(amount);
}

function formatTime(minutes: number): string {
  if (minutes < 60) return `${minutes}min`;
  const hours = Math.floor(minutes / 60);
  const mins = minutes % 60;
  return mins > 0 ? `${hours}h ${mins}min` : `${hours}h`;
}

function printHeader(title: string) {
  console.log(
    `\n${colors.bright}${colors.cyan}${'='.repeat(60)}${colors.reset}`,
  );
  console.log(
    `${colors.bright}${colors.cyan}${title.padStart((60 + title.length) / 2).padEnd(60)}${colors.reset}`,
  );
  console.log(
    `${colors.bright}${colors.cyan}${'='.repeat(60)}${colors.reset}\n`,
  );
}

function printSubheader(title: string) {
  console.log(`\n${colors.bright}${colors.yellow}${title}${colors.reset}`);
  console.log(`${colors.yellow}${'-'.repeat(title.length)}${colors.reset}`);
}

function compareAllChains() {
  printHeader('BLOCKCHAIN DEVELOPER EXPERIENCE COMPARISON');

  // Time to Deploy Comparison
  printSubheader('⏱️  Time to Production (Expert Team)');
  console.log(
    `${'Platform'.padEnd(20)} ${'Setup'.padEnd(10)} ${'Deploy'.padEnd(10)} ${'Total'.padEnd(10)}`,
  );
  console.log('-'.repeat(50));

  Object.entries(BLOCKCHAIN_METRICS).forEach(([key, metrics]) => {
    const totalTime = formatTime(metrics.totalTime);
    const setupTime = formatTime(metrics.setupTime);
    const deployTime = formatTime(metrics.deploymentTime);

    console.log(
      `${metrics.platform.padEnd(20)} ${setupTime.padEnd(10)} ${deployTime.padEnd(10)} ${colors.bright}${totalTime}${colors.reset}`,
    );
  });

  // Cost Comparison
  printSubheader('💰 Deployment & Operation Costs');
  console.log(
    `${'Platform'.padEnd(20)} ${'Deploy'.padEnd(12)} ${'Monthly'.padEnd(12)} ${'Tx Cost'.padEnd(12)}`,
  );
  console.log('-'.repeat(56));

  Object.entries(BLOCKCHAIN_METRICS).forEach(([key, metrics]) => {
    const deployColor =
      metrics.costs.deployment > 100 ? colors.red : colors.green;
    const txColor =
      (metrics.gasMetrics?.simpleTransfer || 0) > 1 ? colors.red : colors.green;

    console.log(
      `${metrics.platform.padEnd(20)} ` +
        `${deployColor}${formatCurrency(metrics.costs.deployment).padEnd(12)}${colors.reset} ` +
        `${formatCurrency(metrics.costs.monthlyOperation).padEnd(12)} ` +
        `${txColor}${formatCurrency(metrics.gasMetrics?.simpleTransfer || 0)}${colors.reset}`,
    );
  });

  // Performance Comparison
  printSubheader('⚡ Performance Metrics');
  console.log(
    `${'Platform'.padEnd(20)} ${'TPS'.padEnd(10)} ${'Block Time'.padEnd(12)} ${'Finality'.padEnd(10)}`,
  );
  console.log('-'.repeat(52));

  Object.entries(BLOCKCHAIN_METRICS).forEach(([key, metrics]) => {
    const tpsColor =
      metrics.performance.tps > 10000 ? colors.green : colors.yellow;
    const finalityColor =
      metrics.performance.finality < 1000 ? colors.green : colors.yellow;

    console.log(
      `${metrics.platform.padEnd(20)} ` +
        `${tpsColor}${metrics.performance.tps.toLocaleString().padEnd(10)}${colors.reset} ` +
        `${(metrics.performance.blockTime + 'ms').padEnd(12)} ` +
        `${finalityColor}${(metrics.performance.finality + 'ms').padEnd(10)}${colors.reset}`,
    );
  });

  // Developer Experience Scores
  printSubheader('👨‍💻 Developer Experience Ratings');
  console.log(
    `${'Platform'.padEnd(20)} ${'Difficulty'.padEnd(12)} ${'Docs'.padEnd(8)} ${'Tools'.padEnd(8)} ${'Overall'.padEnd(10)}`,
  );
  console.log('-'.repeat(58));

  Object.entries(DX_SCORES).forEach(([key, scores]) => {
    const diffColor =
      scores.languageDifficulty <= 5 ? colors.green : colors.red;
    const overallColor =
      scores.overallScore >= 8
        ? colors.green
        : scores.overallScore >= 6
          ? colors.yellow
          : colors.red;

    console.log(
      `${scores.platform.padEnd(20)} ` +
        `${diffColor}${(scores.languageDifficulty + '/10').padEnd(12)}${colors.reset} ` +
        `${(scores.documentationQuality + '/10').padEnd(8)} ` +
        `${(scores.toolingMaturity + '/10').padEnd(8)} ` +
        `${overallColor}${scores.overallScore.toFixed(1).padEnd(10)}${colors.reset}`,
    );
  });

  // Safety Comparison
  printSubheader('🔒 Security & Safety Features');
  console.log(
    `${'Platform'.padEnd(20)} ${'Audit Tools'.padEnd(12)} ${'Security Libs'.padEnd(14)} ${'Safety Rating'.padEnd(14)}`,
  );
  console.log('-'.repeat(60));

  Object.entries(SAFETY_SCORES).forEach(([key, scores]) => {
    const safetyColor =
      scores.safetyRating >= 90
        ? colors.green
        : scores.safetyRating >= 75
          ? colors.yellow
          : colors.red;

    console.log(
      `${scores.platform.padEnd(20)} ` +
        `${(scores.auditTools + '/10').padEnd(12)} ` +
        `${(scores.securityLibraries + '/10').padEnd(14)} ` +
        `${safetyColor}${(scores.safetyRating + '/100').padEnd(14)}${colors.reset}`,
    );
  });
}

function analyzeProject() {
  printHeader('PROJECT REQUIREMENTS ANALYZER');

  // Example project requirements
  const requirements: ProjectRequirements = {
    maxDeploymentCost: 100,
    maxTransactionCost: 1,
    minTps: 1000,
    maxFinality: 5000,
    teamExperience: 'intermediate',
    needsComposability: false,
    prioritizeSafety: true,
  };

  console.log(`${colors.bright}Requirements:${colors.reset}`);
  console.log(
    `- Max deployment cost: ${formatCurrency(requirements.maxDeploymentCost)}`,
  );
  console.log(
    `- Max transaction cost: ${formatCurrency(requirements.maxTransactionCost)}`,
  );
  console.log(`- Minimum TPS: ${requirements.minTps.toLocaleString()}`);
  console.log(`- Max finality: ${requirements.maxFinality}ms`);
  console.log(`- Team experience: ${requirements.teamExperience}`);
  console.log(
    `- Needs composability: ${requirements.needsComposability ? 'Yes' : 'No'}`,
  );
  console.log(
    `- Prioritize safety: ${requirements.prioritizeSafety ? 'Yes' : 'No'}`,
  );

  const recommendations = recommendPlatform(requirements);

  printSubheader('🎯 Recommended Platforms');

  if (recommendations.length === 0) {
    console.log(
      `${colors.red}No platforms meet all requirements!${colors.reset}`,
    );
    return;
  }

  recommendations.forEach((platform, index) => {
    const metrics = BLOCKCHAIN_METRICS[platform];
    const yearlyCost = calculateYearlyCost(platform, 10000);
    const timeToProduction = calculateTimeToProduction(
      platform,
      requirements.teamExperience,
    );

    console.log(
      `\n${colors.bright}${index + 1}. ${metrics.platform}${colors.reset}`,
    );
    console.log(`   Time to production: ${formatTime(timeToProduction)}`);
    console.log(`   Yearly cost (10k tx/mo): ${formatCurrency(yearlyCost)}`);
    console.log(
      `   Deployment cost: ${formatCurrency(metrics.costs.deployment)}`,
    );
    console.log(
      `   Transaction cost: ${formatCurrency(metrics.gasMetrics?.simpleTransfer || 0)}`,
    );
  });
}

function showDeploymentExamples() {
  printHeader('DEPLOYMENT COMMAND EXAMPLES');

  ['ethereum', 'polygon', 'arbitrum', 'base', 'solana', 'sui'].forEach(
    platform => {
      const metrics = BLOCKCHAIN_METRICS[platform];
      if (!metrics) return;

      printSubheader(`📦 ${metrics.platform} Deployment`);
      console.log(generateDeploymentExample(platform));
    },
  );
}

function calculateROI() {
  printHeader('RETURN ON INVESTMENT ANALYSIS');

  const monthlyRevenue = 10000; // $10k MRR target
  const monthlyTransactions = 5000;

  printSubheader('📊 1-Year ROI Comparison ($10k MRR)');
  console.log(
    `${'Platform'.padEnd(20)} ${'Year Cost'.padEnd(12)} ${'Net Profit'.padEnd(12)} ${'ROI %'.padEnd(10)}`,
  );
  console.log('-'.repeat(54));

  Object.entries(BLOCKCHAIN_METRICS).forEach(([key, metrics]) => {
    const yearlyCost = calculateYearlyCost(key, monthlyTransactions);
    const yearlyRevenue = monthlyRevenue * 12;
    const netProfit = yearlyRevenue - yearlyCost;
    const roi = ((netProfit / yearlyCost) * 100).toFixed(1);

    const profitColor =
      netProfit > 100000
        ? colors.green
        : netProfit > 50000
          ? colors.yellow
          : colors.red;

    console.log(
      `${metrics.platform.padEnd(20)} ` +
        `${formatCurrency(yearlyCost).padEnd(12)} ` +
        `${profitColor}${formatCurrency(netProfit).padEnd(12)}${colors.reset} ` +
        `${roi}%`,
    );
  });
}

// Main execution
function main() {
  const args = process.argv.slice(2);
  const command = args[0];

  switch (command) {
    case 'analyze':
      analyzeProject();
      break;
    case 'deploy':
      showDeploymentExamples();
      break;
    case 'roi':
      calculateROI();
      break;
    case 'compare':
    default:
      compareAllChains();
      break;
  }

  console.log(
    `\n${colors.cyan}Run with: compare | analyze | deploy | roi${colors.reset}\n`,
  );
}

main();
