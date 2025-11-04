// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import {KodeusMetricsTrackerV6} from "../contracts/KodeusMetricsTrackerV6.sol";
import "@openzeppelin/contracts/utils/introspection/IERC165.sol";
import "@openzeppelin/contracts/access/IAccessControl.sol";

contract KodeusMetricsTrackerV6Test is Test {
    KodeusMetricsTrackerV6 public tracker;
    
    address public admin = address(0x1);
    address public aggregator = address(0x2);
    address public user1 = address(0x3);
    address public user2 = address(0x4);
    address public unauthorizedUser = address(0x5);
    
    // Test constants
    bytes32 public constant AGENT_ID_1 = keccak256("coding_assistant");
    bytes32 public constant AGENT_ID_2 = keccak256("data_analyst");
    uint32 public constant MCP_ID_1 = 1001;
    uint32 public constant MCP_ID_2 = 1002;
    uint32 public constant TOOL_ID_1 = 5001;
    uint32 public constant TOOL_ID_2 = 5002;
    uint32 public constant TOOL_ID_3 = 5003;
    
    // Events for testing
    event UserMetricsUpdated(
        address indexed userWallet,
        uint128 totalCalls,
        uint128 totalTokensUsed,
        uint32 agentCount,
        uint64 timestamp
    );
    
    event AgentMetricsUpdated(
        bytes32 indexed agentId,
        uint128 totalCalls,
        uint128 totalTokensUsed,
        uint64 timestamp
    );
    
    event MCPMetricsUpdated(
        uint32 indexed mcpId,
        uint128 totalCalls,
        uint128 totalToolsUsed,
        uint64 timestamp
    );
    
    event InteractionLogged(
        address indexed userWallet,
        bytes32 indexed agentId,
        uint128 tokensSpent,
        uint32 mcpCount,
        uint64 timestamp
    );

    event MCPUsageLogged(
        address indexed userWallet,
        bytes32 indexed agentId,
        uint32 indexed mcpId,
        uint128 callsMade,
        uint128 toolsUsedCount,
        uint64 timestamp
    );

    event GlobalToolUsageLogged(
        address indexed userWallet,
        bytes32 indexed agentId,
        uint32 indexed mcpId,
        uint32 toolId,
        uint128 callsMade,
        uint128 feesPaid,
        uint64 timestamp
    );

    event GlobalToolMetricsUpdated(
        uint32 indexed toolId,
        uint32 indexed mcpId,
        uint128 totalCalls,
        uint128 totalToolsFees,
        uint64 timestamp
    );

    function setUp() public {
        vm.startPrank(admin);
        tracker = new KodeusMetricsTrackerV6(admin);
        tracker.grantRole(tracker.AGGREGATOR_ROLE(), aggregator);
        vm.stopPrank();
    }

    // ============ CONSTRUCTOR TESTS ============
    
    function test_Constructor_Success() public view {
        assertTrue(tracker.hasRole(tracker.DEFAULT_ADMIN_ROLE(), admin));
        assertTrue(tracker.hasRole(tracker.ADMIN_ROLE(), admin));
        assertTrue(tracker.hasRole(tracker.AGGREGATOR_ROLE(), admin));
        assertFalse(tracker.paused());
    }
    
    function test_Constructor_ZeroAddress() public {
        vm.expectRevert("Zero admin address");
        new KodeusMetricsTrackerV6(address(0));
    }

    // ============ ACCESS CONTROL TESTS ============
    
    function test_OnlyAggregator_Success() public {
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](1);
        toolUsages[0] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: TOOL_ID_1,
            callsMade: 2,
            toolFeesPaid: 100
        });

        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](1);
        mcpUsages[0] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_1,
            callsMade: 1,
            toolsUsedCount: 2,
            toolUsages: toolUsages
        });
        
        vm.prank(aggregator);
        tracker.logInteraction(user1, AGENT_ID_1, 100, mcpUsages);
        
        // Should succeed without revert
    }
    
    function test_OnlyAggregator_Unauthorized() public {
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](1);
        toolUsages[0] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: TOOL_ID_1,
            callsMade: 2,
            toolFeesPaid: 100
        });

        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](1);
        mcpUsages[0] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_1,
            callsMade: 1,
            toolsUsedCount: 2,
            toolUsages: toolUsages
        });
        
        vm.prank(unauthorizedUser);
        vm.expectRevert("Not aggregator");
        tracker.logInteraction(user1, AGENT_ID_1, 100, mcpUsages);
    }

    // ============ VALIDATION TESTS ============
    
    function test_LogInteraction_EmptyMCPUsages() public {
        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](0);
        
        vm.prank(aggregator);
        vm.expectRevert("No MCP usages provided");
        tracker.logInteraction(user1, AGENT_ID_1, 100, mcpUsages);
    }
    
    function test_LogInteraction_TooManyMCPs() public {
        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](11);
        
        // Create 11 MCPs (more than limit of 10)
        for (uint i = 0; i < 11; i++) {
            KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](1);
            toolUsages[0] = KodeusMetricsTrackerV6.ToolUsage({
                toolId: uint32(i),
                callsMade: 1,
                toolFeesPaid: 10
            });
            
            mcpUsages[i] = KodeusMetricsTrackerV6.MCPUsage({
                mcpId: uint32(i),
                callsMade: 1,
                toolsUsedCount: 1,
                toolUsages: toolUsages
            });
        }
        
        vm.prank(aggregator);
        vm.expectRevert("Too many MCPs (max 10)");
        tracker.logInteraction(user1, AGENT_ID_1, 100, mcpUsages);
    }
    
    function test_LogInteraction_TooManyToolsPerMCP() public {
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](21);
        
        // Create 21 tools (more than limit of 20)
        for (uint i = 0; i < 21; i++) {
            toolUsages[i] = KodeusMetricsTrackerV6.ToolUsage({
                toolId: uint32(i + 1), // Start from 1 to avoid toolId 0
                callsMade: 1,
                toolFeesPaid: 10
            });
        }
        
        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](1);
        mcpUsages[0] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_1,
            callsMade: 1,
            toolsUsedCount: 21,
            toolUsages: toolUsages
        });
        
        vm.prank(aggregator);
        vm.expectRevert("Too many tools per MCP (max 20)");
        tracker.logInteraction(user1, AGENT_ID_1, 100, mcpUsages);
    }
    
    function test_LogInteraction_InvalidToolIdZero() public {
        // Test that toolId 0 is rejected as reserved sentinel value
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](1);
        toolUsages[0] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: 0, // Invalid: toolId 0 is reserved
            callsMade: 1,
            toolFeesPaid: 50
        });

        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](1);
        mcpUsages[0] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_1,
            callsMade: 1,
            toolsUsedCount: 1,
            toolUsages: toolUsages
        });
        
        vm.prank(aggregator);
        vm.expectRevert("Invalid toolId: 0 is reserved");
        tracker.logInteraction(user1, AGENT_ID_1, 100, mcpUsages);
    }

    // ============ CORE FUNCTIONALITY TESTS ============
    
    function test_LogInteraction_NewUserWithTools() public {
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](2);
        toolUsages[0] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: TOOL_ID_1,
            callsMade: 2,
            toolFeesPaid: 100
        });
        toolUsages[1] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: TOOL_ID_2,
            callsMade: 3,
            toolFeesPaid: 150
        });

        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](1);
        mcpUsages[0] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_1,
            callsMade: 2,
            toolsUsedCount: 5,  // 2 + 3 = 5 total calls
            toolUsages: toolUsages
        });
        
        uint64 timestamp = uint64(block.timestamp);
        
        vm.prank(aggregator);
        tracker.logInteraction(user1, AGENT_ID_1, 150, mcpUsages);
        
        // Verify user metrics
        KodeusMetricsTrackerV6.UserMetrics memory userMetrics = tracker.getUserMetrics(user1);
        assertEq(userMetrics.userWallet, user1);
        assertEq(userMetrics.totalCalls, 1);
        assertEq(userMetrics.totalTokensUsed, 150);
        assertEq(userMetrics.agentCount, 1);
        assertEq(userMetrics.firstUsed, timestamp);
        assertEq(userMetrics.lastUsed, timestamp);
        
        // Verify agent metrics
        KodeusMetricsTrackerV6.AgentMetrics memory agentMetrics = tracker.getAgentMetrics(AGENT_ID_1);
        assertEq(agentMetrics.totalCalls, 1);
        assertEq(agentMetrics.totalTokensUsed, 150);
        
        // Verify MCP metrics
        KodeusMetricsTrackerV6.MCPMetrics memory mcpMetrics = tracker.getMCPMetrics(MCP_ID_1);
        assertEq(mcpMetrics.totalCalls, 2);
        assertEq(mcpMetrics.totalToolsUsed, 5); // 2 + 3 calls
        
        // Verify tool 1 metrics
        KodeusMetricsTrackerV6.GlobalToolMetrics memory tool1Metrics = tracker.getGlobalToolMetrics(TOOL_ID_1);
        assertEq(tool1Metrics.toolId, TOOL_ID_1);
        assertEq(tool1Metrics.mcpId, MCP_ID_1);
        assertEq(tool1Metrics.totalCalls, 2);
        assertEq(tool1Metrics.totalToolsFees, 100);
        
        // Verify tool 2 metrics
        KodeusMetricsTrackerV6.GlobalToolMetrics memory tool2Metrics = tracker.getGlobalToolMetrics(TOOL_ID_2);
        assertEq(tool2Metrics.toolId, TOOL_ID_2);
        assertEq(tool2Metrics.mcpId, MCP_ID_1);
        assertEq(tool2Metrics.totalCalls, 3);
        assertEq(tool2Metrics.totalToolsFees, 150);
        
        // Verify global stats
        (
            uint128 totalUsers,
            uint128 totalAgents,
            uint128 totalMCPs,
            uint128 totalInteractions,
            uint128 totalTokensUsed,
            uint128 totalToolsUsed,
            uint128 totalMCPToolsFees
        ) = tracker.getGlobalStats();
        
        assertEq(totalUsers, 1);
        assertEq(totalAgents, 1);
        assertEq(totalMCPs, 1);
        assertEq(totalInteractions, 1);
        assertEq(totalTokensUsed, 150);
        assertEq(totalToolsUsed, 5); // 2 + 3
        assertEq(totalMCPToolsFees, 250); // 100 + 150
    }
    
    function test_GlobalToolUsageEvents() public {
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](1);
        toolUsages[0] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: TOOL_ID_1,
            callsMade: 2,
            toolFeesPaid: 100
        });

        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](1);
        mcpUsages[0] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_1,
            callsMade: 1,
            toolsUsedCount: 2,
            toolUsages: toolUsages
        });
        
        uint64 timestamp = uint64(block.timestamp);
        
        // Expect tool usage event
        vm.expectEmit(true, true, true, true);
        emit GlobalToolUsageLogged(user1, AGENT_ID_1, MCP_ID_1, TOOL_ID_1, 2, 100, timestamp);
        
        vm.prank(aggregator);
        tracker.logInteraction(user1, AGENT_ID_1, 100, mcpUsages);
    }
    
    function test_MultipleMCPsWithTools() public {
        // MCP 1 with 2 tools
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages1 = new KodeusMetricsTrackerV6.ToolUsage[](2);
        toolUsages1[0] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: TOOL_ID_1,
            callsMade: 2,
            toolFeesPaid: 100
        });
        toolUsages1[1] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: TOOL_ID_2,
            callsMade: 1,
            toolFeesPaid: 50
        });
        
        // MCP 2 with 1 tool
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages2 = new KodeusMetricsTrackerV6.ToolUsage[](1);
        toolUsages2[0] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: TOOL_ID_3,
            callsMade: 3,
            toolFeesPaid: 200
        });

        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](2);
        mcpUsages[0] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_1,
            callsMade: 1,
            toolsUsedCount: 3,
            toolUsages: toolUsages1
        });
        mcpUsages[1] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_2,
            callsMade: 1,
            toolsUsedCount: 3,
            toolUsages: toolUsages2
        });
        
        vm.prank(aggregator);
        tracker.logInteraction(user1, AGENT_ID_1, 100, mcpUsages);
        
        // Verify both MCPs
        KodeusMetricsTrackerV6.MCPMetrics memory mcp1Metrics = tracker.getMCPMetrics(MCP_ID_1);
        assertEq(mcp1Metrics.totalCalls, 1);
        assertEq(mcp1Metrics.totalToolsUsed, 3); // 2 + 1 calls
        
        KodeusMetricsTrackerV6.MCPMetrics memory mcp2Metrics = tracker.getMCPMetrics(MCP_ID_2);
        assertEq(mcp2Metrics.totalCalls, 1);
        assertEq(mcp2Metrics.totalToolsUsed, 3);
        
        // Verify all tools
        KodeusMetricsTrackerV6.GlobalToolMetrics memory tool1 = tracker.getGlobalToolMetrics(TOOL_ID_1);
        assertEq(tool1.totalCalls, 2);
        assertEq(tool1.totalToolsFees, 100);
        assertEq(tool1.mcpId, MCP_ID_1);
        
        KodeusMetricsTrackerV6.GlobalToolMetrics memory tool2 = tracker.getGlobalToolMetrics(TOOL_ID_2);
        assertEq(tool2.totalCalls, 1);
        assertEq(tool2.totalToolsFees, 50);
        assertEq(tool2.mcpId, MCP_ID_1);
        
        KodeusMetricsTrackerV6.GlobalToolMetrics memory tool3 = tracker.getGlobalToolMetrics(TOOL_ID_3);
        assertEq(tool3.totalCalls, 3);
        assertEq(tool3.totalToolsFees, 200);
        assertEq(tool3.mcpId, MCP_ID_2);
        
        // Verify global fees
        (,,,,, uint128 totalToolsUsed, uint128 totalMCPToolsFees) = tracker.getGlobalStats();
        assertEq(totalToolsUsed, 6); // 2 + 1 + 3
        assertEq(totalMCPToolsFees, 350); // 100 + 50 + 200
    }
    
    function test_ToolFeeAccumulation() public {
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](1);
        toolUsages[0] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: TOOL_ID_1,
            callsMade: 2,
            toolFeesPaid: 100
        });

        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](1);
        mcpUsages[0] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_1,
            callsMade: 1,
            toolsUsedCount: 2,
            toolUsages: toolUsages
        });
        
        vm.startPrank(aggregator);
        
        // First interaction
        tracker.logInteraction(user1, AGENT_ID_1, 100, mcpUsages);
        
        // Second interaction with same tool
        tracker.logInteraction(user1, AGENT_ID_1, 150, mcpUsages);
        
        vm.stopPrank();
        
        // Verify tool fees accumulated
        KodeusMetricsTrackerV6.GlobalToolMetrics memory tool = tracker.getGlobalToolMetrics(TOOL_ID_1);
        assertEq(tool.totalCalls, 4); // 2 + 2
        assertEq(tool.totalToolsFees, 200); // 100 + 100
        
        // Verify global fees
        (,,,,,, uint128 totalMCPToolsFees) = tracker.getGlobalStats();
        assertEq(totalMCPToolsFees, 200);
    }
    
    function test_UserAgentCount_MultipleAgents() public {
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](1);
        toolUsages[0] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: TOOL_ID_1,
            callsMade: 1,
            toolFeesPaid: 50
        });

        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](1);
        mcpUsages[0] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_1,
            callsMade: 1,
            toolsUsedCount: 1,
            toolUsages: toolUsages
        });
        
        vm.startPrank(aggregator);
        
        // User uses first agent
        tracker.logInteraction(user1, AGENT_ID_1, 100, mcpUsages);
        
        // User uses second agent
        tracker.logInteraction(user1, AGENT_ID_2, 200, mcpUsages);
        
        // User uses first agent again
        tracker.logInteraction(user1, AGENT_ID_1, 150, mcpUsages);
        
        vm.stopPrank();
        
        // Verify user metrics
        KodeusMetricsTrackerV6.UserMetrics memory userMetrics = tracker.getUserMetrics(user1);
        assertEq(userMetrics.totalCalls, 3);
        assertEq(userMetrics.totalTokensUsed, 450);
        assertEq(userMetrics.agentCount, 2); // Two unique agents
        
        // Verify both agents are tracked
        assertTrue(tracker.hasUserUsedAgent(user1, AGENT_ID_1));
        assertTrue(tracker.hasUserUsedAgent(user1, AGENT_ID_2));
    }
    
    function test_MultipleUsers() public {
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](1);
        toolUsages[0] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: TOOL_ID_1,
            callsMade: 1,
            toolFeesPaid: 50
        });

        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](1);
        mcpUsages[0] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_1,
            callsMade: 1,
            toolsUsedCount: 1,
            toolUsages: toolUsages
        });
        
        vm.startPrank(aggregator);
        
        // User 1 interaction
        tracker.logInteraction(user1, AGENT_ID_1, 100, mcpUsages);
        
        // User 2 interaction
        tracker.logInteraction(user2, AGENT_ID_1, 200, mcpUsages);
        
        vm.stopPrank();
        
        // Verify user 1 metrics
        KodeusMetricsTrackerV6.UserMetrics memory user1Metrics = tracker.getUserMetrics(user1);
        assertEq(user1Metrics.totalCalls, 1);
        assertEq(user1Metrics.totalTokensUsed, 100);
        
        // Verify user 2 metrics
        KodeusMetricsTrackerV6.UserMetrics memory user2Metrics = tracker.getUserMetrics(user2);
        assertEq(user2Metrics.totalCalls, 1);
        assertEq(user2Metrics.totalTokensUsed, 200);
        
        // Verify agent metrics (shared)
        KodeusMetricsTrackerV6.AgentMetrics memory agentMetrics = tracker.getAgentMetrics(AGENT_ID_1);
        assertEq(agentMetrics.totalCalls, 2);
        assertEq(agentMetrics.totalTokensUsed, 300);
        
        // Verify tool metrics (shared)
        KodeusMetricsTrackerV6.GlobalToolMetrics memory toolMetrics = tracker.getGlobalToolMetrics(TOOL_ID_1);
        assertEq(toolMetrics.totalCalls, 2);
        assertEq(toolMetrics.totalToolsFees, 100); // 50 + 50
    }

    // ============ GAS EFFICIENCY TESTS ============
    
    function test_GasUsage_SimpleInteraction() public {
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](1);
        toolUsages[0] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: TOOL_ID_1,
            callsMade: 2,
            toolFeesPaid: 100
        });

        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](1);
        mcpUsages[0] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_1,
            callsMade: 1,
            toolsUsedCount: 2,
            toolUsages: toolUsages
        });
        
        uint256 gasBefore = gasleft();
        
        vm.prank(aggregator);
        tracker.logInteraction(user1, AGENT_ID_1, 100, mcpUsages);
        
        uint256 gasUsed = gasBefore - gasleft();
        
        assertTrue(gasUsed < 400000, "Gas usage too high for simple interaction");
        console.log("Gas used for simple interaction with 1 tool:", gasUsed);
    }
    
    function test_GasUsage_MultipleTools() public {
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](5);
        for (uint i = 0; i < 5; i++) {
            toolUsages[i] = KodeusMetricsTrackerV6.ToolUsage({
                toolId: uint32(5001 + i), // Start from 5001 to avoid toolId 0
                callsMade: 2,
                toolFeesPaid: 50
            });
        }

        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](1);
        mcpUsages[0] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_1,
            callsMade: 1,
            toolsUsedCount: 10,
            toolUsages: toolUsages
        });
        
        uint256 gasBefore = gasleft();
        
        vm.prank(aggregator);
        tracker.logInteraction(user1, AGENT_ID_1, 300, mcpUsages);
        
        uint256 gasUsed = gasBefore - gasleft();
        
        assertTrue(gasUsed < 600000, "Gas usage too high for 5 tools");
        console.log("Gas used for 5 tools:", gasUsed);
    }
    
    function test_GasUsage_MaxLoad() public {
        // Test with 10 MCPs, each with 5 tools
        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](10);
        
        for (uint i = 0; i < 10; i++) {
            KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](5);
            for (uint j = 0; j < 5; j++) {
                toolUsages[j] = KodeusMetricsTrackerV6.ToolUsage({
                    toolId: uint32(5001 + i * 5 + j), // Start from 5001 to avoid toolId 0
                    callsMade: 1,
                    toolFeesPaid: 20
                });
            }
            
            mcpUsages[i] = KodeusMetricsTrackerV6.MCPUsage({
                mcpId: uint32(1000 + i),
                callsMade: 1,
                toolsUsedCount: 5,
                toolUsages: toolUsages
            });
        }
        
        uint256 gasBefore = gasleft();
        
        vm.prank(aggregator);
        tracker.logInteraction(user1, AGENT_ID_1, 500, mcpUsages);
        
        uint256 gasUsed = gasBefore - gasleft();
        
        // Should handle max load (10 MCPs * 5 tools = 50 tool usages)
        // This is expected to be higher due to many storage writes
        assertTrue(gasUsed < 5000000, "Gas usage too high for max load");
        console.log("Gas used for 10 MCPs with 5 tools each:", gasUsed);
    }

    // ============ EDGE CASES ============
    
    function test_ZeroToolFees() public {
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](1);
        toolUsages[0] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: TOOL_ID_1,
            callsMade: 2,
            toolFeesPaid: 0
        });

        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](1);
        mcpUsages[0] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_1,
            callsMade: 1,
            toolsUsedCount: 2,
            toolUsages: toolUsages
        });
        
        vm.prank(aggregator);
        tracker.logInteraction(user1, AGENT_ID_1, 100, mcpUsages);
        
        KodeusMetricsTrackerV6.GlobalToolMetrics memory toolMetrics = tracker.getGlobalToolMetrics(TOOL_ID_1);
        assertEq(toolMetrics.totalToolsFees, 0);
        
        (,,,,,, uint128 totalFeesCollected) = tracker.getGlobalStats();
        assertEq(totalFeesCollected, 0);
    }
    
    function test_ZeroTokensSpent() public {
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](1);
        toolUsages[0] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: TOOL_ID_1,
            callsMade: 1,
            toolFeesPaid: 50
        });

        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](1);
        mcpUsages[0] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_1,
            callsMade: 1,
            toolsUsedCount: 1,
            toolUsages: toolUsages
        });
        
        vm.prank(aggregator);
        tracker.logInteraction(user1, AGENT_ID_1, 0, mcpUsages);
        
        KodeusMetricsTrackerV6.UserMetrics memory userMetrics = tracker.getUserMetrics(user1);
        assertEq(userMetrics.totalTokensUsed, 0);
        assertEq(userMetrics.totalCalls, 1);
    }

    // ============ PAUSABLE TESTS ============
    
    function test_Pause_Success() public {
        vm.prank(admin);
        tracker.pause();
        assertTrue(tracker.paused());
    }
    
    function test_Unpause_Success() public {
        vm.prank(admin);
        tracker.pause();
        assertTrue(tracker.paused());
        
        vm.prank(admin);
        tracker.unpause();
        assertFalse(tracker.paused());
    }
    
    function test_LogInteraction_WhenPaused() public {
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](1);
        toolUsages[0] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: TOOL_ID_1,
            callsMade: 1,
            toolFeesPaid: 50
        });

        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](1);
        mcpUsages[0] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_1,
            callsMade: 1,
            toolsUsedCount: 1,
            toolUsages: toolUsages
        });
        
        vm.prank(admin);
        tracker.pause();
        
        vm.prank(aggregator);
        vm.expectRevert();
        tracker.logInteraction(user1, AGENT_ID_1, 100, mcpUsages);
    }
    
    function test_Pause_Unauthorized() public {
        vm.prank(unauthorizedUser);
        vm.expectRevert("Not admin");
        tracker.pause();
    }

    // ============ UTILITY FUNCTIONS ============
    
    function test_SupportsInterface() public view {
        assertTrue(tracker.supportsInterface(type(IERC165).interfaceId));
        assertTrue(tracker.supportsInterface(type(IAccessControl).interfaceId));
    }
    
    function test_HasUserUsedAgent() public {
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](1);
        toolUsages[0] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: TOOL_ID_1,
            callsMade: 1,
            toolFeesPaid: 50
        });

        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](1);
        mcpUsages[0] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_1,
            callsMade: 1,
            toolsUsedCount: 1,
            toolUsages: toolUsages
        });
        
        assertFalse(tracker.hasUserUsedAgent(user1, AGENT_ID_1));
        
        vm.prank(aggregator);
        tracker.logInteraction(user1, AGENT_ID_1, 100, mcpUsages);
        
        assertTrue(tracker.hasUserUsedAgent(user1, AGENT_ID_1));
        assertFalse(tracker.hasUserUsedAgent(user1, AGENT_ID_2));
    }

    // ============ ACCUMULATION TESTS ============
    
    function test_GlobalStatsAccumulation() public {
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](1);
        toolUsages[0] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: TOOL_ID_1,
            callsMade: 2,
            toolFeesPaid: 100
        });

        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](1);
        mcpUsages[0] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_1,
            callsMade: 1,
            toolsUsedCount: 2,
            toolUsages: toolUsages
        });
        
        vm.startPrank(aggregator);
        
        // Multiple interactions
        tracker.logInteraction(user1, AGENT_ID_1, 100, mcpUsages);
        tracker.logInteraction(user2, AGENT_ID_2, 200, mcpUsages);
        tracker.logInteraction(user1, AGENT_ID_2, 150, mcpUsages);
        
        vm.stopPrank();
        
        // Verify global accumulation
        (
            uint128 totalUsers,
            uint128 totalAgents,
            uint128 totalMCPs,
            uint128 totalInteractions,
            uint128 totalTokensUsed,
            uint128 totalToolsUsed,
            uint128 totalMCPToolsFees
        ) = tracker.getGlobalStats();
        
        assertEq(totalUsers, 2);
        assertEq(totalAgents, 2);
        assertEq(totalMCPs, 1);
        assertEq(totalInteractions, 3);
        assertEq(totalTokensUsed, 450);
        assertEq(totalToolsUsed, 6); // 2 + 2 + 2
        assertEq(totalMCPToolsFees, 300); // 100 + 100 + 100
    }
    
    function test_ToolMetricsAccumulation() public {
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](1);
        toolUsages[0] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: TOOL_ID_1,
            callsMade: 5,
            toolFeesPaid: 250
        });

        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](1);
        mcpUsages[0] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_1,
            callsMade: 1,
            toolsUsedCount: 5,
            toolUsages: toolUsages
        });
        
        vm.startPrank(aggregator);
        
        // First interaction
        tracker.logInteraction(user1, AGENT_ID_1, 100, mcpUsages);
        
        // Advance time
        vm.warp(block.timestamp + 100);
        
        // Second interaction
        tracker.logInteraction(user1, AGENT_ID_1, 200, mcpUsages);
        
        // Third interaction
        vm.warp(block.timestamp + 100);
        tracker.logInteraction(user2, AGENT_ID_1, 150, mcpUsages);
        
        vm.stopPrank();
        
        // Verify tool accumulation
        KodeusMetricsTrackerV6.GlobalToolMetrics memory toolMetrics = tracker.getGlobalToolMetrics(TOOL_ID_1);
        assertEq(toolMetrics.totalCalls, 15); // 5 + 5 + 5
        assertEq(toolMetrics.totalToolsFees, 750); // 250 + 250 + 250
        assertTrue(toolMetrics.lastUsed > toolMetrics.firstUsed);
    }

    // ============ TIMESTAMP TESTS ============
    
    function test_TimestampUpdates() public {
        KodeusMetricsTrackerV6.ToolUsage[] memory toolUsages = new KodeusMetricsTrackerV6.ToolUsage[](1);
        toolUsages[0] = KodeusMetricsTrackerV6.ToolUsage({
            toolId: TOOL_ID_1,
            callsMade: 1,
            toolFeesPaid: 50
        });

        KodeusMetricsTrackerV6.MCPUsage[] memory mcpUsages = new KodeusMetricsTrackerV6.MCPUsage[](1);
        mcpUsages[0] = KodeusMetricsTrackerV6.MCPUsage({
            mcpId: MCP_ID_1,
            callsMade: 1,
            toolsUsedCount: 1,
            toolUsages: toolUsages
        });
        
        vm.startPrank(aggregator);
        
        // First interaction
        tracker.logInteraction(user1, AGENT_ID_1, 100, mcpUsages);
        
        // Advance time
        vm.warp(block.timestamp + 1000);
        
        // Second interaction
        tracker.logInteraction(user1, AGENT_ID_1, 200, mcpUsages);
        
        vm.stopPrank();
        
        // Verify user timestamps
        KodeusMetricsTrackerV6.UserMetrics memory userMetrics = tracker.getUserMetrics(user1);
        assertTrue(userMetrics.firstUsed > 0, "User firstUsed should be set");
        assertTrue(userMetrics.lastUsed > userMetrics.firstUsed, "User lastUsed should be after firstUsed");
        
        // Verify agent timestamps
        KodeusMetricsTrackerV6.AgentMetrics memory agentMetrics = tracker.getAgentMetrics(AGENT_ID_1);
        assertTrue(agentMetrics.firstUsed > 0, "Agent firstUsed should be set");
        assertTrue(agentMetrics.lastUsed > agentMetrics.firstUsed, "Agent lastUsed should be after firstUsed");
        
        // Verify MCP timestamps
        KodeusMetricsTrackerV6.MCPMetrics memory mcpMetrics = tracker.getMCPMetrics(MCP_ID_1);
        assertTrue(mcpMetrics.firstUsed > 0, "MCP firstUsed should be set");
        assertTrue(mcpMetrics.lastUsed > mcpMetrics.firstUsed, "MCP lastUsed should be after firstUsed");
        
        // Verify tool timestamps
        KodeusMetricsTrackerV6.GlobalToolMetrics memory toolMetrics = tracker.getGlobalToolMetrics(TOOL_ID_1);
        assertTrue(toolMetrics.firstUsed > 0, "Tool firstUsed should be set");
        assertTrue(toolMetrics.lastUsed > toolMetrics.firstUsed, "Tool lastUsed should be after firstUsed");
    }

    // ============ ROLE MANAGEMENT TESTS ============
    
    function test_GrantAggregatorRole() public {
        address newAggregator = address(0x6);
        
        vm.startPrank(admin);
        // Admin must have DEFAULT_ADMIN_ROLE to grant other roles
        bytes32 aggregatorRole = tracker.AGGREGATOR_ROLE();
        tracker.grantRole(aggregatorRole, newAggregator);
        vm.stopPrank();
        
        assertTrue(tracker.hasRole(aggregatorRole, newAggregator));
    }
    
    function test_RevokeAggregatorRole() public {
        vm.startPrank(admin);
        bytes32 aggregatorRole = tracker.AGGREGATOR_ROLE();
        tracker.revokeRole(aggregatorRole, aggregator);
        vm.stopPrank();
        
        assertFalse(tracker.hasRole(aggregatorRole, aggregator));
    }
}

