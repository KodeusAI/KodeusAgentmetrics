// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";

/**
 * @title KodeusMetricsTrackerV6
 * @author Kodeus AI
 * @notice Comprehensive metrics tracking system for AI agents, MCP servers, and tool usage
 * @dev Tracks user interactions, agent performance, MCP server usage, and individual tool metrics
 *      with fee collection capabilities. Optimized for gas efficiency and scalability.
 * @custom:version 6.0
 * @custom:features Global tool tracking, fee collection, role-based access control, pausable operations
 */
contract KodeusMetricsTrackerV6 is AccessControl, Pausable {
    // ============ ACCESS CONTROL ROLES ============
    /// @dev Admin role - can pause/unpause contract and manage roles
    bytes32 public constant ADMIN_ROLE = keccak256("ADMIN_ROLE");
    /// @dev Aggregator role - can log user interactions and update metrics
    bytes32 public constant AGGREGATOR_ROLE = keccak256("AGGREGATOR_ROLE");

    // ============ DATA STRUCTURES ============
    
    /// @dev User metrics - tracks individual user activity and engagement
    struct UserMetrics {
        address userWallet;      // User's wallet address
        uint128 totalCalls;      // Total number of interactions with AI agents
        uint128 totalTokensUsed; // Total tokens consumed across all interactions
        uint32 agentCount;       // Number of unique agents this user has interacted with
        uint64 firstUsed;        // Timestamp of user's first interaction
        uint64 lastUsed;         // Timestamp of user's most recent interaction
    }

    /// @dev Agent metrics - tracks AI agent performance and usage statistics
    struct AgentMetrics {
        uint128 totalCalls;      // Total number of times this agent has been used
        uint128 totalTokensUsed; // Total tokens consumed by this agent
        uint64 firstUsed;        // Timestamp when this agent was first used
        uint64 lastUsed;         // Timestamp when this agent was last used
    }

    /// @dev MCP metrics - tracks Model Context Protocol server usage and performance
    struct MCPMetrics {
        uint128 totalCalls;      // Total number of calls made to this MCP server
        uint128 totalToolsUsed;  // Total number of tools used from this MCP server
        uint64 firstUsed;        // Timestamp when this MCP was first used
        uint64 lastUsed;         // Timestamp when this MCP was last used
    }

    /// @dev Global tool metrics - tracks individual tool usage and revenue across all MCPs
    struct GlobalToolMetrics {
        uint32 toolId;           // Unique global identifier for this tool
        uint32 mcpId;            // MCP server that owns this tool
        uint128 totalCalls;      // Total number of times this tool has been called
        uint128 totalToolsFees;  // Total fees collected from all tool usage for this MCP
        uint64 firstUsed;        // Timestamp when this tool was first used
        uint64 lastUsed;         // Timestamp when this tool was last used
    }

    /// @dev MCP usage input struct - contains tool usage data for a single MCP server
    struct MCPUsage {
        uint32 mcpId;            // MCP server identifier
        uint128 callsMade;       // Number of calls made to this MCP in this interaction
        uint128 toolsUsedCount;  // Number of different tools used from this MCP
        ToolUsage[] toolUsages;  // Array of individual tool usage details with fees
    }

    /// @dev Individual tool usage within an MCP with fee information
    struct ToolUsage {
        uint32 toolId;           // Global tool identifier
        uint128 callsMade;       // Number of times this tool was called in this interaction
        uint128 toolFeesPaid;    // Fees paid for this specific tool usage
    }

    // ============ STORAGE MAPPINGS ============
    
    /// @dev Maps user addresses to their usage metrics and statistics
    mapping(address => UserMetrics) public userMetrics;
    
    /// @dev Maps agent IDs to their performance metrics and usage statistics
    mapping(bytes32 => AgentMetrics) public agentMetrics;
    
    /// @dev Maps MCP IDs to their usage metrics and performance statistics
    mapping(uint32 => MCPMetrics) public mcpMetrics;
    
    /// @dev Maps global tool IDs to their usage metrics and fee collection data
    mapping(uint32 => GlobalToolMetrics) public globalToolMetrics;
    
    /// @dev Tracks which agents each user has interacted with (for agent count calculation)
    mapping(address => mapping(bytes32 => bool)) public userHasUsedAgent;

    // ============ SYSTEM-WIDE METRICS ============
    
    /// @dev Total number of unique users who have interacted with the system
    uint128 public totalUsers;
    
    /// @dev Total number of unique agents deployed in the system
    uint128 public totalAgents;
    
    /// @dev Total number of unique MCP servers connected to the system
    uint128 public totalMCPs;
    
    /// @dev Total number of user interactions logged
    uint128 public totalInteractions;
    
    /// @dev Total tokens consumed across all interactions
    uint128 public totalTokensUsed;
    
    /// @dev Total tool calls made across all interactions
    uint128 public totalToolsUsed;
    
    /// @dev Total fees collected from all MCP tool usage across the system
    uint128 public totalMCPToolsFees;

    // ============ EVENTS & LOGGING ============
    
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

    // ENHANCED: Global tool usage with fees
    event GlobalToolUsageLogged(
        address indexed userWallet,
        bytes32 indexed agentId,
        uint32 indexed mcpId,
        uint32 toolId,
        uint128 callsMade,
        uint128 toolFeesPaid,
        uint64 timestamp
    );

    // NEW: Global tool metrics updated
    event GlobalToolMetricsUpdated(
        uint32 indexed toolId,
        uint32 indexed mcpId,
        uint128 totalCalls,
        uint128 totalToolsFees,
        uint64 timestamp
    );

    // ============ CONTRACT INITIALIZATION ============
    
    /**
     * @dev Initializes the metrics tracker contract with access control
     * @param initialAdmin Address to be granted all administrative roles
     * @notice The initial admin receives DEFAULT_ADMIN_ROLE, ADMIN_ROLE, and AGGREGATOR_ROLE
     */
    constructor(address initialAdmin) {
        require(initialAdmin != address(0), "Zero admin address");
        _grantRole(DEFAULT_ADMIN_ROLE, initialAdmin);
        _grantRole(ADMIN_ROLE, initialAdmin);
        _grantRole(AGGREGATOR_ROLE, initialAdmin);
    }

    // ============ ACCESS CONTROL MODIFIERS ============
    
    modifier onlyAdmin() {
        require(hasRole(ADMIN_ROLE, msg.sender), "Not admin");
        _;
    }

    modifier onlyAggregator() {
        require(hasRole(AGGREGATOR_ROLE, msg.sender), "Not aggregator");
        _;
    }

    // ============ CORE INTERACTION LOGGING ============
    
    /**
     * @dev Log a complete user interaction with global tool tracking and fees
     * @param userWallet User's wallet address
     * @param agentId Agent identifier (bytes32)
     * @param tokensSpent Total tokens consumed in interaction
     * @param mcpUsages Array of MCP usage data with tool details and fees
     */
    function logInteraction(
        address userWallet,
        bytes32 agentId,
        uint128 tokensSpent,
        MCPUsage[] calldata mcpUsages
    ) external onlyAggregator whenNotPaused {
        // Validate input parameters to prevent gas limit issues
        require(mcpUsages.length > 0, "No MCP usages provided");
        require(mcpUsages.length <= 10, "Too many MCPs (max 10)");
        
        uint64 currentTime = uint64(block.timestamp);
        
        // Update user metrics
        _updateUserMetrics(userWallet, agentId, tokensSpent, currentTime);
        
        // Update agent metrics
        _updateAgentMetrics(agentId, tokensSpent, currentTime);
        
        // Calculate total tools used and fees in this interaction
        uint128 totalToolsUsedInInteraction = 0;
        uint128 totalMCPToolsFeesInInteraction = 0;
        
        // Process each MCP and its tools
        for (uint256 i = 0; i < mcpUsages.length;) {
            MCPUsage calldata mcpUsage = mcpUsages[i];
            
            // Validate tool count per MCP to prevent gas issues
            require(mcpUsage.toolUsages.length <= 20, "Too many tools per MCP (max 20)");
            
            // Update MCP metrics
            _updateMCPMetrics(
                mcpUsage.mcpId,
                mcpUsage.callsMade,
                mcpUsage.toolsUsedCount,
                currentTime
            );
            
            // Update global tool metrics and emit events
            for (uint256 j = 0; j < mcpUsage.toolUsages.length;) {
                ToolUsage calldata toolUsage = mcpUsage.toolUsages[j];
                
                // Update global tool metrics
                _updateGlobalToolMetrics(
                    toolUsage.toolId,
                    mcpUsage.mcpId,
                    toolUsage.callsMade,
                    toolUsage.toolFeesPaid,
                    currentTime
                );
                
                // Emit detailed tool usage event
                emit GlobalToolUsageLogged(
                    userWallet,
                    agentId,
                    mcpUsage.mcpId,
                    toolUsage.toolId,
                    toolUsage.callsMade,
                    toolUsage.toolFeesPaid,
                    currentTime
                );
                
                unchecked {
                    totalToolsUsedInInteraction += toolUsage.callsMade;
                    totalMCPToolsFeesInInteraction += toolUsage.toolFeesPaid;
                    ++j;
                }
            }
            
            // Emit MCP usage event
            emit MCPUsageLogged(
                userWallet,
                agentId,
                mcpUsage.mcpId,
                mcpUsage.callsMade,
                mcpUsage.toolsUsedCount,
                currentTime
            );
            
            unchecked {
                ++i;
            }
        }
        
        // Update global counters
        unchecked {
            totalInteractions++;
            totalTokensUsed += tokensSpent;
            totalToolsUsed += totalToolsUsedInInteraction;
            totalMCPToolsFees += totalMCPToolsFeesInInteraction;
        }
        
        emit InteractionLogged(
            userWallet,
            agentId,
            tokensSpent,
            uint32(mcpUsages.length),
            currentTime
        );
    }

    // ============ INTERNAL METRICS UPDATERS ============
    
    /**
     * @dev Updates user metrics for a given interaction
     * @param userWallet The user's wallet address
     * @param agentId The agent being used
     * @param tokensSpent Tokens consumed in this interaction
     * @param currentTime Current block timestamp
     */
    function _updateUserMetrics(
        address userWallet,
        bytes32 agentId,
        uint128 tokensSpent,
        uint64 currentTime
    ) internal {
        UserMetrics storage user = userMetrics[userWallet];
        
        // Check if new user
        bool isNewUser = (user.userWallet == address(0));
        if (isNewUser) {
            user.userWallet = userWallet;
            user.firstUsed = currentTime;
            unchecked {
                totalUsers++;
            }
        }
        
        // Check if user is using this agent for the first time
        if (!userHasUsedAgent[userWallet][agentId]) {
            userHasUsedAgent[userWallet][agentId] = true;
            unchecked {
                user.agentCount++;
            }
        }
        
        unchecked {
            user.totalCalls++;
            user.totalTokensUsed += tokensSpent;
        }
        user.lastUsed = currentTime;
        
        emit UserMetricsUpdated(
            userWallet, 
            user.totalCalls, 
            user.totalTokensUsed, 
            user.agentCount,
            currentTime
        );
    }

    /**
     * @dev Updates agent metrics for a given interaction
     * @param agentId The agent identifier
     * @param tokensSpent Tokens consumed by this agent
     * @param currentTime Current block timestamp
     */
    function _updateAgentMetrics(
        bytes32 agentId,
        uint128 tokensSpent,
        uint64 currentTime
    ) internal {
        AgentMetrics storage agent = agentMetrics[agentId];
        
        // Check if new agent
        if (agent.firstUsed == 0) {
            agent.firstUsed = currentTime;
            unchecked {
                totalAgents++;
            }
        }
        
        unchecked {
            agent.totalCalls++;
            agent.totalTokensUsed += tokensSpent;
        }
        agent.lastUsed = currentTime;
        
        emit AgentMetricsUpdated(agentId, agent.totalCalls, agent.totalTokensUsed, currentTime);
    }

    /**
     * @dev Updates MCP metrics for a given interaction
     * @param mcpId The MCP server identifier
     * @param callsMade Number of calls made to this MCP
     * @param toolsUsedCount Number of tools used from this MCP
     * @param currentTime Current block timestamp
     */
    function _updateMCPMetrics(
        uint32 mcpId,
        uint128 callsMade,
        uint128 toolsUsedCount,
        uint64 currentTime
    ) internal {
        MCPMetrics storage mcp = mcpMetrics[mcpId];
        
        // Check if new MCP
        if (mcp.firstUsed == 0) {
            mcp.firstUsed = currentTime;
            unchecked {
                totalMCPs++;
            }
        }
        
        unchecked {
            mcp.totalCalls += callsMade;
            mcp.totalToolsUsed += toolsUsedCount;
        }
        mcp.lastUsed = currentTime;
        
        emit MCPMetricsUpdated(mcpId, mcp.totalCalls, mcp.totalToolsUsed, currentTime);
    }

    /**
     * @dev Updates global tool metrics for a given interaction
     * @param toolId The global tool identifier (must be non-zero)
     * @param mcpId The MCP server that owns this tool
     * @param callsMade Number of calls made to this tool
     * @param toolFeesPaid Fees paid for this tool usage
     * @param currentTime Current block timestamp
     * @notice toolId == 0 is reserved as a sentinel value and is not allowed
     */
    function _updateGlobalToolMetrics(
        uint32 toolId,
        uint32 mcpId,
        uint128 callsMade,
        uint128 toolFeesPaid,
        uint64 currentTime
    ) internal {
        // Validate toolId is not zero (reserved as sentinel value)
        require(toolId != 0, "Invalid toolId: 0 is reserved");
        
        GlobalToolMetrics storage tool = globalToolMetrics[toolId];
        
        // Check if new tool (toolId will be 0 for uninitialized)
        if (tool.toolId == 0) {
            tool.toolId = toolId;
            tool.mcpId = mcpId;
            tool.firstUsed = currentTime;
        }
        
        unchecked {
            tool.totalCalls += callsMade;
            tool.totalToolsFees += toolFeesPaid;
        }
        tool.lastUsed = currentTime;
        
        emit GlobalToolMetricsUpdated(toolId, mcpId, tool.totalCalls, tool.totalToolsFees, currentTime);
    }

    // ============ DATA RETRIEVAL FUNCTIONS ============
    
    /**
     * @dev Retrieves user metrics for a specific wallet address
     * @param userWallet The user's wallet address
     * @return UserMetrics struct containing user's usage statistics
     */
    function getUserMetrics(address userWallet) external view returns (UserMetrics memory) {
        return userMetrics[userWallet];
    }

    /**
     * @dev Retrieves agent metrics for a specific agent
     * @param agentId The agent identifier
     * @return AgentMetrics struct containing agent's performance statistics
     */
    function getAgentMetrics(bytes32 agentId) external view returns (AgentMetrics memory) {
        return agentMetrics[agentId];
    }

    /**
     * @dev Retrieves MCP metrics for a specific MCP server
     * @param mcpId The MCP server identifier
     * @return MCPMetrics struct containing MCP's usage statistics
     */
    function getMCPMetrics(uint32 mcpId) external view returns (MCPMetrics memory) {
        return mcpMetrics[mcpId];
    }

    /**
     * @dev Retrieves global tool metrics for a specific tool
     * @param toolId The global tool identifier
     * @return GlobalToolMetrics struct containing tool's usage and fee statistics
     */
    function getGlobalToolMetrics(uint32 toolId) external view returns (GlobalToolMetrics memory) {
        return globalToolMetrics[toolId];
    }

    /**
     * @dev Checks if a user has previously interacted with a specific agent
     * @param userWallet The user's wallet address
     * @param agentId The agent identifier
     * @return bool True if user has used this agent, false otherwise
     */
    function hasUserUsedAgent(address userWallet, bytes32 agentId) external view returns (bool) {
        return userHasUsedAgent[userWallet][agentId];
    }

    /**
     * @dev Retrieves global system statistics including usage and revenue metrics
     * @return _totalUsers Total number of unique users
     * @return _totalAgents Total number of unique agents
     * @return _totalMCPs Total number of unique MCP servers
     * @return _totalInteractions Total number of user interactions
     * @return _totalTokensUsed Total tokens consumed across all interactions
     * @return _totalToolsUsed Total tool calls made across all interactions
     * @return _totalMCPToolsFees Total fees collected from MCP tool usage
     */
    function getGlobalStats() external view returns (
        uint128 _totalUsers,
        uint128 _totalAgents,
        uint128 _totalMCPs,
        uint128 _totalInteractions,
        uint128 _totalTokensUsed,
        uint128 _totalToolsUsed,
        uint128 _totalMCPToolsFees
    ) {
        return (
            totalUsers,
            totalAgents,
            totalMCPs,
            totalInteractions,
            totalTokensUsed,
            totalToolsUsed,
            totalMCPToolsFees
        );
    }

    // ============ ADMINISTRATIVE FUNCTIONS ============
    
    /**
     * @dev Pauses all contract operations in case of emergency
     * @notice Only callable by addresses with ADMIN_ROLE
     * @notice When paused, logInteraction() calls will revert
     */
    function pause() external onlyAdmin {
        _pause();
    }

    /**
     * @dev Resumes contract operations after being paused
     * @notice Only callable by addresses with ADMIN_ROLE
     * @notice Restores normal functionality to logInteraction() calls
     */
    function unpause() external onlyAdmin {
        _unpause();
    }

    /**
     * @dev Checks if the contract supports a specific interface
     * @param interfaceId The interface identifier to check
     * @return bool True if the interface is supported, false otherwise
     */
    function supportsInterface(bytes4 interfaceId) 
        public view virtual override(AccessControl) returns (bool) {
        return super.supportsInterface(interfaceId);
    }
}
