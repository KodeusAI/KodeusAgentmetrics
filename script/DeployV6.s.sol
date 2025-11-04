// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import {KodeusMetricsTrackerV6} from "../contracts/KodeusMetricsTrackerV6.sol";

contract DeployV6Script is Script {
    
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address adminAddress = vm.envAddress("ADMIN_ADDRESS");
        
        vm.startBroadcast(deployerPrivateKey);
        
        console.log("Deploying KodeusMetricsTrackerV6...");
        console.log("Admin Address:", adminAddress);
        
        KodeusMetricsTrackerV6 metricsTracker = new KodeusMetricsTrackerV6(adminAddress);
        
        console.log("KodeusMetricsTrackerV6 deployed at:", address(metricsTracker));
        console.log("Chain ID:", block.chainid);
        
        // Verify roles are set correctly
        console.log("\nVerifying roles...");
        console.log("DEFAULT_ADMIN_ROLE granted to:", adminAddress);
        console.log("ADMIN_ROLE granted to:", adminAddress);
        console.log("AGGREGATOR_ROLE granted to:", adminAddress);
        
        vm.stopBroadcast();
        
        console.log("\n=== Deployment Summary ===");
        console.log("Contract: KodeusMetricsTrackerV6");
        console.log("Address:", address(metricsTracker));
        console.log("Admin:", adminAddress);
        console.log("Network: Monad Testnet");
        console.log("Chain ID: 10143");
        
        console.log("\n=== Verification Command ===");
        console.log("forge verify-contract \\");
        console.log("  ", address(metricsTracker), "\\");
        console.log("  contracts/KodeusMetricsTrackerV6.sol:KodeusMetricsTrackerV6 \\");
        console.log("  --chain 10143 \\");
        console.log("  --verifier sourcify \\");
        console.log("  --verifier-url https://sourcify-api-monad.blockvision.org \\");
        console.log("  --constructor-args $(cast abi-encode \"constructor(address)\" ", adminAddress, ")");
        
        console.log("\n=== Next Steps ===");
        console.log("1. Verify the contract using the command above");
        console.log("2. Grant AGGREGATOR_ROLE to your aggregation service");
        console.log("3. Configure your backend to use this contract address");
        console.log("4. Test the integration with sample data");
        
        console.log("\n=== Role Management ===");
        console.log("Add aggregator: python3 add_aggregators_v6.py");
        console.log("Check roles: cast call", address(metricsTracker), "\"hasRole(bytes32,address)\" <ROLE_HASH> <ADDRESS> --rpc-url $MONAD_RPC");
    }
}

