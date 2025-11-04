# KodeusMetricsTrackerV6

Tracks AI agent interactions, MCP server usage, and tool metrics with fee collection.

## Features

- User, Agent, and MCP metrics tracking
- Global tool usage tracking with fees
- Role-based access control
- Gas optimized
- 100% test coverage

## Build & Test

```bash
forge build
forge test
forge coverage
```

## Deploy

```bash
cp .env.example .env
# Edit .env
forge script script/DeployV6.s.sol --rpc-url $MONAD_RPC --broadcast
```

## Important

- `toolId == 0` is reserved and will be rejected
- Valid tool IDs: 1 to 4,294,967,295

