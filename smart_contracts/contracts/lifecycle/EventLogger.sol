// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../core/AccessControl.sol";
import "../core/ValidationRules.sol";

/**
 * @title EventLogger
 * @notice Comprehensive event logging for QLDB-compatible audit trail
 * @dev Emits events in REVISION_DETAILS format compatible with ledger-replicator
 * 
 * Event Format (matches QLDB Kinesis):
 * - recordType: Always "REVISION_DETAILS"
 * - tableName: "programme", "company", "project", "programmesl", "credit_blocks", "overall"
 * - entityId: Primary key of the entity
 * - data: ABI-encoded entity data
 * - version: Document version number
 * - txTime: Transaction timestamp
 * 
 * Source: Verified against QLDB service implementations
 * - qldb-kinesis-replicator.service.ts (event format)
 * - process.event.service.ts (event processing)
 */
contract EventLogger is CarbonAccessControl, ValidationRules {
    
    // ============================================================================
    // CONSTANTS
    // ============================================================================
    
    /// @notice Record type constant (matches QLDB)
    string public constant RECORD_TYPE = "REVISION_DETAILS";
    
    /// @notice Table name constants (matches QLDB table names)
    string public constant TABLE_PROGRAMME = "programme";
    string public constant TABLE_COMPANY = "company";
    string public constant TABLE_PROJECT = "project";
    string public constant TABLE_PROGRAMME_SL = "programmesl";
    string public constant TABLE_CREDIT_BLOCKS = "credit_blocks";
    string public constant TABLE_OVERALL = "overall";
    
    // ============================================================================
    // STATE VARIABLES
    // ============================================================================
    
    /// @notice Document version tracking (tableName => entityId => version)
    mapping(string => mapping(string => uint256)) public documentVersions;
    
    /// @notice Event counter for unique event IDs
    uint256 public eventCounter;
    
    /// @notice Last event timestamp per table
    mapping(string => uint256) public lastEventTime;
    
    /// @notice Event log storage (optional on-chain storage)
    mapping(uint256 => EventRecord) public eventRecords;
    
    /// @notice Enable/disable on-chain event storage
    bool public storeEventsOnChain;
    
    // ============================================================================
    // STRUCTS
    // ============================================================================
    
    /// @notice Event record structure for on-chain storage
    struct EventRecord {
        uint256 eventId;
        string recordType;
        string tableName;
        string entityId;
        bytes data;
        uint256 version;
        uint256 txTime;
        TxType txType;
        address initiator;
        uint256 blockNumber;
    }
    
    /// @notice Event metadata for queries
    struct EventMetadata {
        string tableName;
        string entityId;
        uint256 version;
        uint256 txTime;
        TxType txType;
    }
    
    // ============================================================================
    // EVENTS - REVISION_DETAILS Format (QLDB Compatible)
    // ============================================================================
    
    /**
     * @notice Main revision details event (matches QLDB Kinesis format)
     * @dev This is the primary event that ledger-replicator will consume
     * Format matches QLDB REVISION_DETAILS for compatibility
     */
    event RevisionDetails(
        string recordType,           // Always "REVISION_DETAILS"
        string indexed tableName,    // Table name (programme, company, etc.)
        string entityId,             // Primary key value
        bytes data,                  // ABI-encoded entity data
        uint256 version,             // Document version
        uint256 txTime,              // Transaction timestamp
        TxType txType,               // Transaction type
        uint256 indexed eventId,     // Unique event ID
        uint256 indexed blockNumber  // Block number for ordering
    );
    
    /**
     * @notice Programme table revision event
     */
    event ProgrammeRevision(
        string indexed programmeId,
        bytes data,
        uint256 version,
        TxType txType,
        uint256 txTime
    );
    
    /**
     * @notice Company table revision event
     */
    event CompanyRevision(
        uint256 indexed companyId,
        bytes data,
        uint256 version,
        TxType txType,
        uint256 txTime
    );
    
    /**
     * @notice Project table revision event
     */
    event ProjectRevision(
        string indexed refId,
        bytes data,
        uint256 version,
        TxType txType,
        uint256 txTime
    );
    
    /**
     * @notice ProgrammeSL table revision event
     */
    event ProgrammeSlRevision(
        string indexed programmeId,
        bytes data,
        uint256 version,
        TxType txType,
        uint256 txTime
    );
    
    /**
     * @notice Credit blocks table revision event
     */
    event CreditBlockRevision(
        string indexed creditBlockId,
        bytes data,
        uint256 version,
        TxType txType,
        uint256 txTime
    );
    
    /**
     * @notice Overall (company balance) table revision event
     */
    event OverallRevision(
        string indexed txId,
        uint256 indexed companyId,
        bytes data,
        uint256 version,
        TxType txType,
        uint256 txTime
    );
    
    /**
     * @notice Credit transaction event (for audit trail)
     */
    event CreditTransaction(
        uint256 indexed eventId,
        string indexed programmeId,
        uint256 indexed companyId,
        TxType txType,
        uint256 creditAmount,
        uint256 balanceBefore,
        uint256 balanceAfter,
        string txRef,
        uint256 txTime
    );
    
    /**
     * @notice Stage transition event
     */
    event StageTransition(
        uint256 indexed eventId,
        string indexed entityId,
        string tableName,
        uint8 oldStage,
        uint8 newStage,
        TxType txType,
        address initiator,
        uint256 txTime
    );
    
    /**
     * @notice Generic audit log event
     */
    event AuditLog(
        uint256 indexed eventId,
        string indexed tableName,
        string indexed entityId,
        string action,
        bytes details,
        address initiator,
        uint256 txTime
    );
    
    // ============================================================================
    // CONSTRUCTOR
    // ============================================================================
    
    constructor() CarbonAccessControl() {
        storeEventsOnChain = false; // Default: events only emitted, not stored
    }
    
    // ============================================================================
    // PROGRAMME EVENT LOGGING
    // ============================================================================
    
    /**
     * @notice Log programme revision
     * @dev Called when programme state changes
     * @param programmeId Programme ID
     * @param programmeData ABI-encoded Programme struct
     * @param txType Transaction type
     */
    function logProgrammeRevision(
        string memory programmeId,
        bytes memory programmeData,
        TxType txType
    ) external onlyAuthorizationRoles returns (uint256) {
        // Increment version
        documentVersions[TABLE_PROGRAMME][programmeId]++;
        uint256 version = documentVersions[TABLE_PROGRAMME][programmeId];
        
        // Generate event ID
        uint256 eventId = ++eventCounter;
        uint256 txTime = block.timestamp;
        
        // Emit REVISION_DETAILS (QLDB-compatible format)
        emit RevisionDetails(
            RECORD_TYPE,
            TABLE_PROGRAMME,
            programmeId,
            programmeData,
            version,
            txTime,
            txType,
            eventId,
            block.number
        );
        
        // Emit table-specific event
        emit ProgrammeRevision(
            programmeId,
            programmeData,
            version,
            txType,
            txTime
        );
        
        // Store on-chain if enabled
        if (storeEventsOnChain) {
            _storeEvent(eventId, TABLE_PROGRAMME, programmeId, programmeData, version, txTime, txType);
        }
        
        lastEventTime[TABLE_PROGRAMME] = txTime;
        
        return eventId;
    }
    
    // ============================================================================
    // COMPANY EVENT LOGGING
    // ============================================================================
    
    /**
     * @notice Log company revision
     * @dev Called when company state changes
     * @param companyId Company ID
     * @param companyData ABI-encoded Company struct
     * @param txType Transaction type
     */
    function logCompanyRevision(
        uint256 companyId,
        bytes memory companyData,
        TxType txType
    ) external onlyAuthorizationRoles returns (uint256) {
        string memory entityId = _uint256ToString(companyId);
        
        // Increment version
        documentVersions[TABLE_COMPANY][entityId]++;
        uint256 version = documentVersions[TABLE_COMPANY][entityId];
        
        // Generate event ID
        uint256 eventId = ++eventCounter;
        uint256 txTime = block.timestamp;
        
        // Emit REVISION_DETAILS
        emit RevisionDetails(
            RECORD_TYPE,
            TABLE_COMPANY,
            entityId,
            companyData,
            version,
            txTime,
            txType,
            eventId,
            block.number
        );
        
        // Emit table-specific event
        emit CompanyRevision(
            companyId,
            companyData,
            version,
            txType,
            txTime
        );
        
        // Store on-chain if enabled
        if (storeEventsOnChain) {
            _storeEvent(eventId, TABLE_COMPANY, entityId, companyData, version, txTime, txType);
        }
        
        lastEventTime[TABLE_COMPANY] = txTime;
        
        return eventId;
    }
    
    // ============================================================================
    // PROJECT EVENT LOGGING
    // ============================================================================
    
    /**
     * @notice Log project revision
     * @dev Called when project state changes
     * @param refId Project reference ID
     * @param projectData ABI-encoded Project struct
     * @param txType Transaction type
     */
    function logProjectRevision(
        string memory refId,
        bytes memory projectData,
        TxType txType
    ) external onlyAuthorizationRoles returns (uint256) {
        // Increment version
        documentVersions[TABLE_PROJECT][refId]++;
        uint256 version = documentVersions[TABLE_PROJECT][refId];
        
        // Generate event ID
        uint256 eventId = ++eventCounter;
        uint256 txTime = block.timestamp;
        
        // Emit REVISION_DETAILS
        emit RevisionDetails(
            RECORD_TYPE,
            TABLE_PROJECT,
            refId,
            projectData,
            version,
            txTime,
            txType,
            eventId,
            block.number
        );
        
        // Emit table-specific event
        emit ProjectRevision(
            refId,
            projectData,
            version,
            txType,
            txTime
        );
        
        // Store on-chain if enabled
        if (storeEventsOnChain) {
            _storeEvent(eventId, TABLE_PROJECT, refId, projectData, version, txTime, txType);
        }
        
        lastEventTime[TABLE_PROJECT] = txTime;
        
        return eventId;
    }
    
    // ============================================================================
    // PROGRAMME SL EVENT LOGGING
    // ============================================================================
    
    /**
     * @notice Log ProgrammeSL revision
     * @dev Called when Sri Lanka programme state changes
     * @param programmeId ProgrammeSL ID
     * @param programmeSlData ABI-encoded ProgrammeSl struct
     * @param txType Transaction type
     */
    function logProgrammeSlRevision(
        string memory programmeId,
        bytes memory programmeSlData,
        TxType txType
    ) external onlyAuthorizationRoles returns (uint256) {
        // Increment version
        documentVersions[TABLE_PROGRAMME_SL][programmeId]++;
        uint256 version = documentVersions[TABLE_PROGRAMME_SL][programmeId];
        
        // Generate event ID
        uint256 eventId = ++eventCounter;
        uint256 txTime = block.timestamp;
        
        // Emit REVISION_DETAILS
        emit RevisionDetails(
            RECORD_TYPE,
            TABLE_PROGRAMME_SL,
            programmeId,
            programmeSlData,
            version,
            txTime,
            txType,
            eventId,
            block.number
        );
        
        // Emit table-specific event
        emit ProgrammeSlRevision(
            programmeId,
            programmeSlData,
            version,
            txType,
            txTime
        );
        
        // Store on-chain if enabled
        if (storeEventsOnChain) {
            _storeEvent(eventId, TABLE_PROGRAMME_SL, programmeId, programmeSlData, version, txTime, txType);
        }
        
        lastEventTime[TABLE_PROGRAMME_SL] = txTime;
        
        return eventId;
    }
    
    // ============================================================================
    // CREDIT BLOCKS EVENT LOGGING
    // ============================================================================
    
    /**
     * @notice Log credit block revision
     * @dev Called when credit block state changes
     * @param creditBlockId Credit block ID
     * @param creditBlockData ABI-encoded CreditBlock struct
     * @param txType Transaction type
     */
    function logCreditBlockRevision(
        string memory creditBlockId,
        bytes memory creditBlockData,
        TxType txType
    ) external onlyAuthorizationRoles returns (uint256) {
        // Increment version
        documentVersions[TABLE_CREDIT_BLOCKS][creditBlockId]++;
        uint256 version = documentVersions[TABLE_CREDIT_BLOCKS][creditBlockId];
        
        // Generate event ID
        uint256 eventId = ++eventCounter;
        uint256 txTime = block.timestamp;
        
        // Emit REVISION_DETAILS
        emit RevisionDetails(
            RECORD_TYPE,
            TABLE_CREDIT_BLOCKS,
            creditBlockId,
            creditBlockData,
            version,
            txTime,
            txType,
            eventId,
            block.number
        );
        
        // Emit table-specific event
        emit CreditBlockRevision(
            creditBlockId,
            creditBlockData,
            version,
            txType,
            txTime
        );
        
        // Store on-chain if enabled
        if (storeEventsOnChain) {
            _storeEvent(eventId, TABLE_CREDIT_BLOCKS, creditBlockId, creditBlockData, version, txTime, txType);
        }
        
        lastEventTime[TABLE_CREDIT_BLOCKS] = txTime;
        
        return eventId;
    }
    
    // ============================================================================
    // OVERALL (COMPANY BALANCE) EVENT LOGGING
    // ============================================================================
    
    /**
     * @notice Log overall (company balance) revision
     * @dev Called when company credit balance changes
     * @param txId Transaction ID (format: "companyId" or "companyId#account")
     * @param companyId Company ID
     * @param overallData ABI-encoded balance data
     * @param txType Transaction type
     */
    function logOverallRevision(
        string memory txId,
        uint256 companyId,
        bytes memory overallData,
        TxType txType
    ) external onlyAuthorizationRoles returns (uint256) {
        // Increment version
        documentVersions[TABLE_OVERALL][txId]++;
        uint256 version = documentVersions[TABLE_OVERALL][txId];
        
        // Generate event ID
        uint256 eventId = ++eventCounter;
        uint256 txTime = block.timestamp;
        
        // Emit REVISION_DETAILS
        emit RevisionDetails(
            RECORD_TYPE,
            TABLE_OVERALL,
            txId,
            overallData,
            version,
            txTime,
            txType,
            eventId,
            block.number
        );
        
        // Emit table-specific event
        emit OverallRevision(
            txId,
            companyId,
            overallData,
            version,
            txType,
            txTime
        );
        
        // Store on-chain if enabled
        if (storeEventsOnChain) {
            _storeEvent(eventId, TABLE_OVERALL, txId, overallData, version, txTime, txType);
        }
        
        lastEventTime[TABLE_OVERALL] = txTime;
        
        return eventId;
    }
    
    // ============================================================================
    // CREDIT TRANSACTION LOGGING
    // ============================================================================
    
    /**
     * @notice Log credit transaction with full details
     * @dev For detailed audit trail of credit operations
     * @param programmeId Programme ID
     * @param companyId Company ID
     * @param txType Transaction type
     * @param creditAmount Credit amount involved
     * @param balanceBefore Balance before transaction
     * @param balanceAfter Balance after transaction
     * @param txRef Transaction reference
     */
    function logCreditTransaction(
        string memory programmeId,
        uint256 companyId,
        TxType txType,
        uint256 creditAmount,
        uint256 balanceBefore,
        uint256 balanceAfter,
        string memory txRef
    ) external onlyAuthorizationRoles returns (uint256) {
        uint256 eventId = ++eventCounter;
        
        emit CreditTransaction(
            eventId,
            programmeId,
            companyId,
            txType,
            creditAmount,
            balanceBefore,
            balanceAfter,
            txRef,
            block.timestamp
        );
        
        return eventId;
    }
    
    // ============================================================================
    // STAGE TRANSITION LOGGING
    // ============================================================================
    
    /**
     * @notice Log stage transition
     * @dev For tracking project/programme lifecycle changes
     * @param entityId Entity ID (project refId or programmeId)
     * @param tableName Table name
     * @param oldStage Previous stage
     * @param newStage New stage
     * @param txType Transaction type
     */
    function logStageTransition(
        string memory entityId,
        string memory tableName,
        uint8 oldStage,
        uint8 newStage,
        TxType txType
    ) external onlyAuthorizationRoles returns (uint256) {
        uint256 eventId = ++eventCounter;
        
        emit StageTransition(
            eventId,
            entityId,
            tableName,
            oldStage,
            newStage,
            txType,
            msg.sender,
            block.timestamp
        );
        
        return eventId;
    }
    
    // ============================================================================
    // GENERIC AUDIT LOGGING
    // ============================================================================
    
    /**
     * @notice Log generic audit event
     * @dev For any action that needs audit trail
     * @param tableName Table name
     * @param entityId Entity ID
     * @param action Action description
     * @param details Additional details (ABI-encoded)
     */
    function logAudit(
        string memory tableName,
        string memory entityId,
        string memory action,
        bytes memory details
    ) external onlyAuthorizationRoles returns (uint256) {
        uint256 eventId = ++eventCounter;
        
        emit AuditLog(
            eventId,
            tableName,
            entityId,
            action,
            details,
            msg.sender,
            block.timestamp
        );
        
        return eventId;
    }
    
    // ============================================================================
    // BATCH EVENT LOGGING
    // ============================================================================
    
    /**
     * @notice Log multiple revisions in a single transaction
     * @dev Gas-efficient batch logging
     * @param tableNames Array of table names
     * @param entityIds Array of entity IDs
     * @param dataArray Array of ABI-encoded data
     * @param txTypes Array of transaction types
     */
    function logBatchRevisions(
        string[] memory tableNames,
        string[] memory entityIds,
        bytes[] memory dataArray,
        TxType[] memory txTypes
    ) external onlyAuthorizationRoles returns (uint256[] memory) {
        require(
            tableNames.length == entityIds.length &&
            entityIds.length == dataArray.length &&
            dataArray.length == txTypes.length,
            "EventLogger: Array length mismatch"
        );
        
        uint256[] memory eventIds = new uint256[](tableNames.length);
        
        for (uint256 i = 0; i < tableNames.length; i++) {
            // Increment version
            documentVersions[tableNames[i]][entityIds[i]]++;
            uint256 version = documentVersions[tableNames[i]][entityIds[i]];
            
            // Generate event ID
            uint256 eventId = ++eventCounter;
            uint256 txTime = block.timestamp;
            
            // Emit REVISION_DETAILS
            emit RevisionDetails(
                RECORD_TYPE,
                tableNames[i],
                entityIds[i],
                dataArray[i],
                version,
                txTime,
                txTypes[i],
                eventId,
                block.number
            );
            
            eventIds[i] = eventId;
            lastEventTime[tableNames[i]] = txTime;
        }
        
        return eventIds;
    }
    
    // ============================================================================
    // INTERNAL FUNCTIONS
    // ============================================================================
    
    /**
     * @notice Store event on-chain (optional)
     */
    function _storeEvent(
        uint256 eventId,
        string memory tableName,
        string memory entityId,
        bytes memory data,
        uint256 version,
        uint256 txTime,
        TxType txType
    ) internal {
        eventRecords[eventId] = EventRecord({
            eventId: eventId,
            recordType: RECORD_TYPE,
            tableName: tableName,
            entityId: entityId,
            data: data,
            version: version,
            txTime: txTime,
            txType: txType,
            initiator: msg.sender,
            blockNumber: block.number
        });
    }
    
    /**
     * @notice Convert uint256 to string
     */
    function _uint256ToString(uint256 value) internal pure returns (string memory) {
        if (value == 0) {
            return "0";
        }
        uint256 temp = value;
        uint256 digits;
        while (temp != 0) {
            digits++;
            temp /= 10;
        }
        bytes memory buffer = new bytes(digits);
        while (value != 0) {
            digits -= 1;
            buffer[digits] = bytes1(uint8(48 + uint256(value % 10)));
            value /= 10;
        }
        return string(buffer);
    }
    
    // ============================================================================
    // ADMIN FUNCTIONS
    // ============================================================================
    
    /**
     * @notice Enable/disable on-chain event storage
     * @dev On-chain storage increases gas cost but provides queryability
     * @param enabled True to enable storage
     */
    function setStoreEventsOnChain(bool enabled) external onlyRole(ROOT_ROLE) {
        storeEventsOnChain = enabled;
    }
    
    // ============================================================================
    // VIEW FUNCTIONS
    // ============================================================================
    
    /**
     * @notice Get document version
     * @param tableName Table name
     * @param entityId Entity ID
     * @return Current version number
     */
    function getDocumentVersion(
        string memory tableName,
        string memory entityId
    ) external view returns (uint256) {
        return documentVersions[tableName][entityId];
    }
    
    /**
     * @notice Get event record (if stored on-chain)
     * @param eventId Event ID
     * @return EventRecord struct
     */
    function getEventRecord(uint256 eventId) external view returns (EventRecord memory) {
        return eventRecords[eventId];
    }
    
    /**
     * @notice Get last event time for a table
     * @param tableName Table name
     * @return Last event timestamp
     */
    function getLastEventTime(string memory tableName) external view returns (uint256) {
        return lastEventTime[tableName];
    }
    
    /**
     * @notice Get total event count
     * @return Total number of events logged
     */
    function getTotalEventCount() external view returns (uint256) {
        return eventCounter;
    }
    
    /**
     * @notice Check if events are stored on-chain
     * @return True if on-chain storage is enabled
     */
    function isStoringEventsOnChain() external view returns (bool) {
        return storeEventsOnChain;
    }
}
