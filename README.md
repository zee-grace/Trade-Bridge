# Trade Bridge - Automated Market Maker

## Overview

Trade Bridge is an innovative Automated Market Maker (AMM) smart contract built for the Stacks blockchain using Clarity. It features a unique **dynamic fee structure** based on user reputation and includes comprehensive liquidity management capabilities.

### Key Features

- 🔄 **Automated Market Making** - Constant product formula (x*y=k) for token swaps
- 📊 **Dynamic Fee Structure** - Trading fees adjust based on user reputation (0.1% - 1.0%)
- 🏆 **Reputation System** - Users earn reputation through successful trading, reducing their fees
- 💧 **Liquidity Pools** - Full liquidity provision with LP token rewards
- 🛡️ **Security Features** - Slippage protection, emergency pause, and comprehensive error handling
- 👨‍💼 **Admin Controls** - Owner-managed pool creation and fee adjustments

## Architecture

### Core Components

1. **Liquidity Pools** - Store token reserves and manage trading pairs
2. **Reputation System** - Tracks user behavior and adjusts fees dynamically
3. **Trading Engine** - Executes swaps with personalized fee rates
4. **Liquidity Management** - Add/remove liquidity with fair share distribution

### Fee Structure

| Reputation Score | Fee Rate | Description |
|------------------|----------|-------------|
| < 50 | No trading | Below minimum reputation threshold |
| 50-499 | 0.3% (base) | Standard trading fee |
| 500+ | 0.1-0.3% | Discounted fees up to 0.2% reduction |

### Reputation Scoring

**Positive Factors:**
- Volume-based boosts: +10 points per 100k volume traded
- Successful trades: +5 points per trade
- Long-term participation

**Negative Factors:**
- Failed transactions: -10 points per failure
- Reputation decay: 0.05% per block (prevents hoarding)

## Contract Functions

### Read-Only Functions

#### `get-pool(token-a, token-b)`
Returns pool information for a trading pair.
```clojure
(contract-call? .trade-bridge get-pool 'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.token-a 'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.token-b)
```

#### `get-reputation(user)`
Returns user reputation score and statistics.
```clojure
(contract-call? .trade-bridge get-reputation tx-sender)
```

#### `calculate-dynamic-fee(user, base-pool-fee)`
Calculates personalized fee rate for a user.

#### `get-amount-out(amount-in, reserve-in, reserve-out, fee-rate)`
Estimates output amount for a given input.

### Public Functions

#### `create-pool(token-a, token-b, amount-a, amount-b)`
**Owner Only** - Creates a new liquidity pool.
```clojure
(contract-call? .trade-bridge create-pool 
  'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.token-a 
  'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.token-b 
  u1000000 u1000000)
```

#### `add-liquidity(token-a, token-b, amount-a, amount-b, min-shares)`
Adds liquidity to an existing pool and receives LP shares.
```clojure
(contract-call? .trade-bridge add-liquidity 
  'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.token-a 
  'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.token-b 
  u100000 u100000 u90000)
```

#### `remove-liquidity(token-a, token-b, shares, min-amount-a, min-amount-b)`
Removes liquidity and burns LP shares.

#### `swap-exact-tokens-for-tokens(token-in, token-out, amount-in, min-amount-out)`
Executes a token swap with dynamic fees.
```clojure
(contract-call? .trade-bridge swap-exact-tokens-for-tokens 
  'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.token-a 
  'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.token-b 
  u10000 u9500)
```

### Admin Functions

#### `set-protocol-fee(new-fee)`
**Owner Only** - Updates protocol fee (max 0.5%).

#### `update-pool-fee(token-a, token-b, new-fee)`
**Owner Only** - Updates specific pool fee rate.

#### `set-contract-pause(paused)`
**Owner Only** - Emergency pause/unpause contract.

## Error Codes

| Code | Error | Description |
|------|-------|-------------|
| u100 | `err-owner-only` | Function restricted to contract owner |
| u101 | `err-not-found` | Resource not found |
| u102 | `err-insufficient-balance` | Insufficient token balance |
| u103 | `err-invalid-amount` | Invalid amount provided |
| u104 | `err-slippage-exceeded` | Slippage tolerance exceeded |
| u105 | `err-pool-not-found` | Trading pool does not exist |
| u106 | `err-invalid-fee` | Fee rate outside valid range |
| u107 | `err-reputation-too-low` | Insufficient reputation to trade |

## Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Stacks development environment
- Node.js and npm for testing

### Installation

1. Clone the repository
```bash
git clone <repository-url>
cd trade-bridge
```

2. Check contract syntax
```bash
clarinet check
```

3. Run tests
```bash
npm install
npm test
```

### Deployment

1. Update `Clarinet.toml` with your network configuration
2. Deploy to testnet:
```bash
clarinet deploy --testnet
```

## Usage Examples

### Basic Trading Flow

1. **Check Reputation**
```clojure
(contract-call? .trade-bridge get-reputation tx-sender)
```

2. **Get Quote**
```clojure
(contract-call? .trade-bridge get-amount-out u10000 u1000000 u1000000 u30)
```

3. **Execute Swap**
```clojure
(contract-call? .trade-bridge swap-exact-tokens-for-tokens 
  .token-a .token-b u10000 u9500)
```

### Liquidity Provider Flow

1. **Add Liquidity**
```clojure
(contract-call? .trade-bridge add-liquidity 
  .token-a .token-b u100000 u100000 u90000)
```

2. **Check Position**
```clojure
(contract-call? .trade-bridge get-lp-position .token-a .token-b tx-sender)
```

3. **Remove Liquidity**
```clojure
(contract-call? .trade-bridge remove-liquidity 
  .token-a .token-b u50000 u45000 u45000)
```

## Security Considerations

### Implemented Safeguards

- ✅ **Access Control** - Critical functions restricted to owner
- ✅ **Input Validation** - All parameters validated
- ✅ **Slippage Protection** - Minimum output guarantees
- ✅ **Emergency Pause** - Circuit breaker functionality
- ✅ **Reputation Gates** - Minimum reputation for trading

### Known Limitations

- ⚠️ **Centralization Risk** - Single owner controls key functions
- ⚠️ **Token Integration** - Requires external token transfer logic
- ⚠️ **Price Oracles** - No external price feed integration
- ⚠️ **MEV Protection** - Limited protection against extractable value

## Testing

The contract includes comprehensive tests covering:

- Pool creation and management
- Liquidity operations
- Token swapping with fees
- Reputation system mechanics
- Error handling scenarios
- Admin function restrictions

Run tests with:
```bash
clarinet test
```

## Roadmap

### Phase 1 (Current)
- [x] Core AMM functionality
- [x] Dynamic fee system
- [x] Reputation mechanics
- [x] Basic security features

### Phase 2 (Planned)
- [ ] Multi-signature governance
- [ ] Token transfer integration
- [ ] Advanced fee models
- [ ] Cross-chain compatibility

### Phase 3 (Future)
- [ ] Decentralized governance
- [ ] Oracle price feeds
- [ ] Yield farming rewards
- [ ] Advanced trading features

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests for new functionality
5. Ensure all tests pass
6. Submit a pull request

## License

This project is licensed under the MIT License - see the LICENSE file for details.
