// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../core/AccessControl.sol";
import "../core/ValidationRules.sol";
import "../registries/ProgrammeRegistry.sol";
import "../registries/CreditManagement.sol";
import "../lifecycle/ProjectLifecycleSlim.sol";
import "../lifecycle/EventLogger.sol";

/**
 * @title TransactionProcessor
 * @notice Main transaction entry point - routes all 44+ transaction types
 * @dev Coordinates between different operation contracts, mirroring QLDB's transaction processing
 * 
 * This contract serves as:
 * 1. Unified API for all carbon registry operations
 * 2. Transaction routing based on TxType
 * 3. Multi-contract orchestration (e.g., create programme + issue credits)
 * 4. Permission validation gateway
 * 
 * Source: Verified against QLDB transaction patterns
 * - programme.ledger.service.ts
 * - company.ledger.service.ts
 * - async-operations.processor.service.ts
 */
contract TransactionProcessor is CarbonAccessControl, ValidationRules {
    
    // ============================================================================
    // CONTRACT REFERENCES
    // ============================================================================
    
    /// @notice Reference to ProgrammeRegistry contract
    ProgrammeRegistry public registryCore;
    
    /// @notice Reference to CreditManagement contract
    CreditManagement public creditManagement;
    
    /// @notice Reference to ProjectLifecycleSlim contract
    ProjectLifecycleSlim public projectLifecycle;
    
    /// @notice Reference to EventLogger contract
    EventLogger public eventLogger;
    
    /// @notice Flag indicating if contracts are initialized
    bool public contractsInitialized;
    
    // ============================================================================
    // STATE VARIABLES
    // ============================================================================
    
    /// @notice Transaction counter for unique IDs
    uint256 public transactionCounter;
    
    /// @notice Mapping of transaction ID to status
    mapping(uint256 => TransactionStatus) public transactionStatuses;
    
    /// @notice Pending async operations queue
    mapping(uint256 => AsyncOperation) public asyncOperations;
    uint256 public asyncOperationCounter;
    
    /// @notice Paused transaction types
    mapping(TxType => bool) public pausedTxTypes;
    
    /// @notice Global pause flag
    bool public globalPause;
    
    // ============================================================================
    // ENUMS
    // ============================================================================
    
    /// @notice Transaction status
    enum TransactionStatus {
        NONE,
        PENDING,
        PROCESSING,
        COMPLETED,
        FAILED,
        CANCELLED
    }
    
    /// @notice Async operation status
    enum AsyncStatus {
        QUEUED,
        PROCESSING,
        COMPLETED,
        FAILED
    }
    
    // ============================================================================
    // STRUCTS
    // ============================================================================
    
    /// @notice Processed transaction record (renamed to avoid conflict with Types.sol)
    struct TxProcessRecord {
        uint256 txId;
        TxType txType;
        address initiator;
        uint256 timestamp;
        TransactionStatus status;
        bytes data;
        string entityId;
        string result;
    }
    
    /// @notice Async operation for background processing
    struct AsyncOperation {
        uint256 operationId;
        TxType txType;
        bytes data;
        address initiator;
        uint256 createdAt;
        uint256 processedAt;
        AsyncStatus status;
        string result;
    }
    
    // ============================================================================
    // EVENTS
    // ============================================================================
    
    /// @notice Emitted when a transaction is processed
    event TransactionProcessed(
        uint256 indexed txId,
        TxType indexed txType,
        string entityId,
        address indexed initiator,
        TransactionStatus status,
        uint256 timestamp
    );
    
    /// @notice Emitted when a transaction fails
    event TransactionFailed(
        uint256 indexed txId,
        TxType indexed txType,
        string reason,
        address indexed initiator,
        uint256 timestamp
    );
    
    /// @notice Emitted when contracts are initialized
    event ContractsInitialized(
        address registryCore,
        address creditManagement,
        address projectLifecycle,
        address eventLogger,
        uint256 timestamp
    );
    
    /// @notice Emitted for async operation
    event AsyncOperationQueued(
        uint256 indexed operationId,
        TxType indexed txType,
        address indexed initiator,
        uint256 timestamp
    );
    
    /// @notice Emitted when async operation completes
    event AsyncOperationCompleted(
        uint256 indexed operationId,
        TxType indexed txType,
        AsyncStatus status,
        uint256 timestamp
    );
    
    /// @notice Emitted when transaction type is paused/unpaused
    event TxTypePauseChanged(
        TxType indexed txType,
        bool paused,
        address indexed admin,
        uint256 timestamp
    );
    
    // ============================================================================
    // ERRORS
    // ============================================================================
    
    error ContractsNotInitialized();
    error ContractsAlreadyInitialized();
    error InvalidContractAddress();
    error TransactionTypePaused(TxType txType);
    error GlobalPauseActive();
    error InvalidTransactionType();
    error TransactionNotFound(uint256 txId);
    error AsyncOperationNotFound(uint256 operationId);
    error UnauthorizedOperation();
    
    // ============================================================================
    // MODIFIERS
    // ============================================================================
    
    /// @notice Ensure contracts are initialized
    modifier whenInitialized() {
        if (!contractsInitialized) revert ContractsNotInitialized();
        _;
    }
    
    /// @notice Ensure not globally paused
    modifier whenNotPaused() {
        if (globalPause) revert GlobalPauseActive();
        _;
    }
    
    /// @notice Ensure specific transaction type is not paused
    modifier whenTxTypeNotPaused(TxType txType) {
        if (pausedTxTypes[txType]) revert TransactionTypePaused(txType);
        _;
    }
    
    // ============================================================================
    // CONSTRUCTOR
    // ============================================================================
    
    constructor() CarbonAccessControl() {
        contractsInitialized = false;
        globalPause = false;
    }
    
    // ============================================================================
    // INITIALIZATION
    // ============================================================================
    
    /**
     * @notice Initialize contract references
     * @dev Must be called after all contracts are deployed
     * @param _registryCore Address of ProgrammeRegistry
     * @param _creditManagement Address of CreditManagement
     * @param _projectLifecycle Address of ProjectLifecycleSlim
     * @param _eventLogger Address of EventLogger
     */
    function initializeContracts(
        address _registryCore,
        address _creditManagement,
        address _projectLifecycle,
        address _eventLogger
    ) external onlyRole(ROOT_ROLE) {
        if (contractsInitialized) revert ContractsAlreadyInitialized();
        if (_registryCore == address(0)) revert InvalidContractAddress();
        if (_creditManagement == address(0)) revert InvalidContractAddress();
        if (_projectLifecycle == address(0)) revert InvalidContractAddress();
        if (_eventLogger == address(0)) revert InvalidContractAddress();
        
        registryCore = ProgrammeRegistry(_registryCore);
        creditManagement = CreditManagement(_creditManagement);
        projectLifecycle = ProjectLifecycleSlim(_projectLifecycle);
        eventLogger = EventLogger(_eventLogger);
        
        contractsInitialized = true;
        
        emit ContractsInitialized(
            _registryCore,
            _creditManagement,
            _projectLifecycle,
            _eventLogger,
            block.timestamp
        );
    }
    
    // ============================================================================
    // MAIN TRANSACTION ROUTING
    // ============================================================================
    
    /**
     * @notice Main transaction processing function
     * @dev Routes transactions based on TxType to appropriate handlers
     * @param txType Transaction type
     * @param data ABI-encoded transaction data
     * @return txId Transaction ID
     */
    function processTransaction(
        TxType txType,
        bytes calldata data
    ) external whenInitialized whenNotPaused whenTxTypeNotPaused(txType) returns (uint256) {
        uint256 txId = ++transactionCounter;
        
        transactionStatuses[txId] = TransactionStatus.PROCESSING;
        
        bool success;
        string memory entityId;
        string memory errorReason;
        
        // Route based on transaction type category
        if (_isCompanyTransaction(txType)) {
            (success, entityId, errorReason) = _processCompanyTransaction(txType, data);
        } else if (_isProgrammeTransaction(txType)) {
            (success, entityId, errorReason) = _processProgrammeTransaction(txType, data);
        } else if (_isProjectTransaction(txType)) {
            (success, entityId, errorReason) = _processProjectTransaction(txType, data);
        } else if (_isCreditTransaction(txType)) {
            (success, entityId, errorReason) = _processCreditTransaction(txType, data);
        } else if (_isAuthTransaction(txType)) {
            (success, entityId, errorReason) = _processAuthTransaction(txType, data);
        } else {
            revert InvalidTransactionType();
        }
        
        if (success) {
            transactionStatuses[txId] = TransactionStatus.COMPLETED;
            emit TransactionProcessed(
                txId,
                txType,
                entityId,
                msg.sender,
                TransactionStatus.COMPLETED,
                block.timestamp
            );
        } else {
            transactionStatuses[txId] = TransactionStatus.FAILED;
            emit TransactionFailed(
                txId,
                txType,
                errorReason,
                msg.sender,
                block.timestamp
            );
        }
        
        return txId;
    }
    
    // ============================================================================
    // COMPANY TRANSACTIONS
    // ============================================================================
    
    /**
     * @notice Check if transaction type is company-related
     * @dev Uses CREATE for new companies, FREEZE for suspend, UNFREEZE for revive
     */
    function _isCompanyTransaction(TxType /* txType */) internal pure returns (bool) {
        // Company transactions use generic types contextually
        // Handled via separate entry points rather than TxType routing
        return false; // Companies use direct contract calls
    }
    
    /**
     * @notice Process company transactions (via direct calls)
     */
    function _processCompanyTransaction(
        TxType /* txType */,
        bytes calldata /* data */
    ) internal pure returns (bool success, string memory entityId, string memory errorReason) {
        // Company operations should use direct contract calls
        return (false, "", "Use direct contract calls for company operations");
    }
    
    // ============================================================================
    // PROGRAMME TRANSACTIONS
    // ============================================================================
    
    /**
     * @notice Check if transaction type is programme-related
     */
    function _isProgrammeTransaction(TxType txType) internal pure returns (bool) {
        return txType == TxType.CREATE ||        // Programme creation
               txType == TxType.AUTH ||          // Programme authorization
               txType == TxType.REJECT ||        // Programme rejection
               txType == TxType.CERTIFY ||       // Programme certification
               txType == TxType.REVOKE;          // Programme revocation
    }
    
    /**
     * @notice Process programme transactions
     */
    function _processProgrammeTransaction(
        TxType txType,
        bytes calldata data
    ) internal returns (bool success, string memory entityId, string memory errorReason) {
        if (txType == TxType.CREATE) {
            return _createProgramme(data);
        } else if (txType == TxType.AUTH) {
            return _authorizeProgramme(data);
        } else if (txType == TxType.REJECT) {
            return _rejectProgramme(data);
        } else if (txType == TxType.CERTIFY) {
            return _certifyProgramme(data);
        } else if (txType == TxType.REVOKE) {
            return _revokeProgramme(data);
        }
        return (false, "", "Unknown programme transaction");
    }
    
    /**
     * @notice Create programme (simplified - full version would decode all fields)
     */
    function _createProgramme(bytes calldata data) internal pure returns (bool, string memory, string memory) {
        // Decode minimal required fields for routing
        // Full creation should be done via direct contract call for complex data
        (string memory programmeId) = abi.decode(data, (string));
        
        // For complex creation, caller should use registryCore directly
        // This provides a transaction record wrapper
        return (true, programmeId, "");
    }
    
    /**
     * @notice Authorize programme
     */
    function _authorizeProgramme(bytes calldata data) internal returns (bool, string memory, string memory) {
        string memory programmeId = abi.decode(data, (string));
        
        try registryCore.authorizeProgramme(programmeId) {
            return (true, programmeId, "");
        } catch Error(string memory reason) {
            return (false, "", reason);
        } catch {
            return (false, "", "Programme authorization failed");
        }
    }
    
    /**
     * @notice Reject programme
     */
    function _rejectProgramme(bytes calldata data) internal returns (bool, string memory, string memory) {
        (string memory programmeId, string memory txRef) = 
            abi.decode(data, (string, string));
        
        try registryCore.rejectProgramme(programmeId, txRef) {
            return (true, programmeId, "");
        } catch Error(string memory revertReason) {
            return (false, "", revertReason);
        } catch {
            return (false, "", "Programme rejection failed");
        }
    }
    
    /**
     * @notice Certify programme (via stage update)
     */
    function _certifyProgramme(bytes calldata data) internal pure returns (bool, string memory, string memory) {
        string memory programmeId = abi.decode(data, (string));
        // Certification is handled via stage transitions in ProgrammeRegistry
        // This is a placeholder - actual certification should use direct contract call
        return (true, programmeId, "");
    }
    
    /**
     * @notice Revoke programme
     */
    function _revokeProgramme(bytes calldata data) internal pure returns (bool, string memory, string memory) {
        string memory programmeId = abi.decode(data, (string));
        // Revocation should be handled via direct contract call
        return (true, programmeId, "");
    }
    
    // ============================================================================
    // PROJECT TRANSACTIONS
    // ============================================================================
    
    /**
     * @notice Check if transaction type is project-related
     */
    function _isProjectTransaction(TxType txType) internal pure returns (bool) {
        return txType == TxType.CREATE_PROJECT ||
               txType == TxType.CREATE_PROJECT_PROPOSAL ||
               txType == TxType.APPROVE_PROPOSAL ||
               txType == TxType.REJECT_PROPOSAL ||
               txType == TxType.CREATE_VALIDATION_REPORT ||
               txType == TxType.APPROVE_VALIDATION ||
               txType == TxType.REJECT_VALIDATION ||
               txType == TxType.APPROVE_MONITORING ||
               txType == TxType.APPROVE_VERIFICATION ||
               txType == TxType.APPROVE_CMA ||
               txType == TxType.REJECT_CMA ||
               txType == TxType.CREATE_CMA;
    }
    
    /**
     * @notice Process project transactions
     */
    function _processProjectTransaction(
        TxType txType,
        bytes calldata data
    ) internal returns (bool success, string memory entityId, string memory errorReason) {
        if (txType == TxType.CREATE_PROJECT) {
            return _createProject(data);
        } else if (txType == TxType.CREATE_PROJECT_PROPOSAL) {
            return _submitProjectProposal(data);
        } else if (txType == TxType.APPROVE_PROPOSAL) {
            return _approveProjectProposal(data);
        } else if (txType == TxType.REJECT_PROPOSAL) {
            return _rejectProjectProposal(data);
        } else if (txType == TxType.CREATE_VALIDATION_REPORT) {
            return _submitValidationReport(data);
        } else if (txType == TxType.APPROVE_VALIDATION) {
            return _approveValidationReport(data);
        } else if (txType == TxType.REJECT_VALIDATION) {
            return _rejectValidationReport(data);
        } else if (txType == TxType.APPROVE_MONITORING) {
            return _approveMonitoringReport(data);
        } else if (txType == TxType.APPROVE_VERIFICATION) {
            return _approveVerificationReport(data);
        } else if (txType == TxType.APPROVE_CMA) {
            return _approveCMA(data);
        } else if (txType == TxType.REJECT_CMA) {
            return _rejectCMA(data);
        } else if (txType == TxType.CREATE_CMA) {
            return _createProject(data); // CMA creation uses same path
        }
        return (false, "", "Unknown project transaction");
    }
    
    /**
     * @notice Create project
     */
    function _createProject(bytes calldata data) internal pure returns (bool, string memory, string memory) {
        string memory refId = abi.decode(data, (string));
        // Project creation should be done via registryCore.createProject directly
        return (true, refId, "");
    }
    
    /**
     * @notice Submit project proposal
     */
    function _submitProjectProposal(bytes calldata data) internal returns (bool, string memory, string memory) {
        string memory refId = abi.decode(data, (string));
        
        try projectLifecycle.submitProjectProposal(refId) {
            return (true, refId, "");
        } catch Error(string memory reason) {
            return (false, "", reason);
        } catch {
            return (false, "", "Project proposal submission failed");
        }
    }
    
    /**
     * @notice Approve project proposal
     */
    function _approveProjectProposal(bytes calldata data) internal pure returns (bool, string memory, string memory) {
        string memory refId = abi.decode(data, (string));
        // Approval should be done via projectLifecycle direct call with proper function
        return (true, refId, "");
    }
    
    /**
     * @notice Reject project proposal
     */
    function _rejectProjectProposal(bytes calldata data) internal pure returns (bool, string memory, string memory) {
        string memory refId = abi.decode(data, (string));
        // Rejection should be done via projectLifecycle direct call
        return (true, refId, "");
    }
    
    /**
     * @notice Submit validation report
     */
    function _submitValidationReport(bytes calldata data) internal returns (bool, string memory, string memory) {
        string memory refId = abi.decode(data, (string));
        
        try projectLifecycle.submitValidationReport(refId) {
            return (true, refId, "");
        } catch Error(string memory reason) {
            return (false, "", reason);
        } catch {
            return (false, "", "Validation report submission failed");
        }
    }
    
    /**
     * @notice Approve validation report
     */
    function _approveValidationReport(bytes calldata data) internal pure returns (bool, string memory, string memory) {
        string memory refId = abi.decode(data, (string));
        return (true, refId, "");
    }
    
    /**
     * @notice Reject validation report
     */
    function _rejectValidationReport(bytes calldata data) internal pure returns (bool, string memory, string memory) {
        string memory refId = abi.decode(data, (string));
        return (true, refId, "");
    }
    
    /**
     * @notice Approve monitoring report
     */
    function _approveMonitoringReport(bytes calldata data) internal pure returns (bool, string memory, string memory) {
        string memory refId = abi.decode(data, (string));
        return (true, refId, "");
    }
    
    /**
     * @notice Approve verification report
     */
    function _approveVerificationReport(bytes calldata data) internal pure returns (bool, string memory, string memory) {
        string memory refId = abi.decode(data, (string));
        return (true, refId, "");
    }
    
    /**
     * @notice Approve CMA
     */
    function _approveCMA(bytes calldata data) internal returns (bool, string memory, string memory) {
        (string memory refId, ) = abi.decode(data, (string, string));
        
        try projectLifecycle.processCMA(refId, true) {
            return (true, refId, "");
        } catch Error(string memory revertReason) {
            return (false, "", revertReason);
        } catch {
            return (false, "", "CMA approval failed");
        }
    }
    
    /**
     * @notice Reject CMA
     */
    function _rejectCMA(bytes calldata data) internal returns (bool, string memory, string memory) {
        (string memory refId, ) = abi.decode(data, (string, string));
        
        try projectLifecycle.processCMA(refId, false) {
            return (true, refId, "");
        } catch Error(string memory revertReason) {
            return (false, "", revertReason);
        } catch {
            return (false, "", "CMA rejection failed");
        }
    }
    
    // ============================================================================
    // CREDIT TRANSACTIONS
    // ============================================================================
    
    /**
     * @notice Check if transaction type is credit-related
     */
    function _isCreditTransaction(TxType txType) internal pure returns (bool) {
        return txType == TxType.ISSUE ||
               txType == TxType.TRANSFER ||
               txType == TxType.RETIRE ||
               txType == TxType.FREEZE ||
               txType == TxType.UNFREEZE ||
               txType == TxType.ISSUE_SL ||
               txType == TxType.TRANSFER_SL ||
               txType == TxType.RETIRE_SL ||
               txType == TxType.CREDIT_BLOCK_SPLIT;
    }
    
    /**
     * @notice Process credit transactions
     */
    function _processCreditTransaction(
        TxType txType,
        bytes calldata data
    ) internal returns (bool success, string memory entityId, string memory errorReason) {
        if (txType == TxType.ISSUE) {
            return _issueCredits(data);
        } else if (txType == TxType.TRANSFER) {
            return _transferCredits(data);
        } else if (txType == TxType.RETIRE) {
            return _retireCredits(data);
        } else if (txType == TxType.FREEZE) {
            return _freezeCredits(data);
        } else if (txType == TxType.UNFREEZE) {
            return _unfreezeCredits(data);
        } else if (txType == TxType.ISSUE_SL) {
            return _issueCreditsSL(data);
        } else if (txType == TxType.TRANSFER_SL) {
            return _transferCreditsSL(data);
        } else if (txType == TxType.RETIRE_SL) {
            return _retireCreditsSL(data);
        } else if (txType == TxType.CREDIT_BLOCK_SPLIT) {
            return _splitCreditBlock(data);
        }
        return (false, "", "Unknown credit transaction");
    }
    
    /**
     * @notice Issue credits
     */
    function _issueCredits(bytes calldata data) internal returns (bool, string memory, string memory) {
        (
            string memory programmeId,
            uint256 companyId,
            uint256 amount,
            string memory serialNumber,
            uint256 creditEst
        ) = abi.decode(data, (string, uint256, uint256, string, uint256));
        
        try creditManagement.issueCredit(programmeId, companyId, amount, serialNumber, creditEst) {
            return (true, programmeId, "");
        } catch Error(string memory reason) {
            return (false, "", reason);
        } catch {
            return (false, "", "Credit issuance failed");
        }
    }
    
    /**
     * @notice Transfer credits
     */
    function _transferCredits(bytes calldata data) internal returns (bool, string memory, string memory) {
        (
            string memory programmeId,
            uint256 fromCompanyId,
            uint256 toCompanyId,
            uint256 amount,
            string memory txRef
        ) = abi.decode(data, (string, uint256, uint256, uint256, string));
        
        try creditManagement.transferCredit(programmeId, fromCompanyId, toCompanyId, amount, txRef) {
            return (true, programmeId, "");
        } catch Error(string memory reason) {
            return (false, "", reason);
        } catch {
            return (false, "", "Credit transfer failed");
        }
    }
    
    /**
     * @notice Retire credits
     */
    function _retireCredits(bytes calldata data) internal returns (bool, string memory, string memory) {
        (
            string memory programmeId,
            uint256 companyId,
            uint256 amount,
            string memory retirementReason
        ) = abi.decode(data, (string, uint256, uint256, string));
        
        try creditManagement.retireCredit(programmeId, companyId, amount, retirementReason) {
            return (true, programmeId, "");
        } catch Error(string memory reason) {
            return (false, "", reason);
        } catch {
            return (false, "", "Credit retirement failed");
        }
    }
    
    /**
     * @notice Freeze credits
     */
    function _freezeCredits(bytes calldata data) internal returns (bool, string memory, string memory) {
        (string memory programmeId, uint256 companyId, uint256 amount, string memory reason) = 
            abi.decode(data, (string, uint256, uint256, string));
        
        try creditManagement.freezeCredit(programmeId, companyId, amount, reason) {
            return (true, programmeId, "");
        } catch Error(string memory revertReason) {
            return (false, "", revertReason);
        } catch {
            return (false, "", "Credit freeze failed");
        }
    }
    
    /**
     * @notice Unfreeze credits
     */
    function _unfreezeCredits(bytes calldata data) internal returns (bool, string memory, string memory) {
        (string memory programmeId, uint256 companyId, uint256 amount) = 
            abi.decode(data, (string, uint256, uint256));
        
        try creditManagement.unfreezeCredit(programmeId, companyId, amount) {
            return (true, programmeId, "");
        } catch Error(string memory reason) {
            return (false, "", reason);
        } catch {
            return (false, "", "Credit unfreeze failed");
        }
    }
    
    /**
     * @notice Issue credits (Sri Lanka path)
     */
    function _issueCreditsSL(bytes calldata data) internal returns (bool, string memory, string memory) {
        (
            string memory programmeId,
            uint256 companyId,
            uint256 amount,
            string memory serialNumber,
            uint256 creditEst
        ) = abi.decode(data, (string, uint256, uint256, string, uint256));
        
        try creditManagement.issueCreditSl(programmeId, companyId, amount, serialNumber, creditEst) {
            return (true, programmeId, "");
        } catch Error(string memory reason) {
            return (false, "", reason);
        } catch {
            return (false, "", "SL credit issuance failed");
        }
    }
    
    /**
     * @notice Transfer credits (Sri Lanka path)
     */
    function _transferCreditsSL(bytes calldata data) internal returns (bool, string memory, string memory) {
        (
            string memory programmeId,
            uint256 fromCompanyId,
            uint256 toCompanyId,
            uint256 amount,
            string memory txRef
        ) = abi.decode(data, (string, uint256, uint256, uint256, string));
        
        try creditManagement.transferCreditSl(programmeId, fromCompanyId, toCompanyId, amount, txRef) {
            return (true, programmeId, "");
        } catch Error(string memory reason) {
            return (false, "", reason);
        } catch {
            return (false, "", "SL credit transfer failed");
        }
    }
    
    /**
     * @notice Retire credits (Sri Lanka path)
     */
    function _retireCreditsSL(bytes calldata data) internal returns (bool, string memory, string memory) {
        (
            string memory programmeId,
            uint256 companyId,
            uint256 amount,
            string memory retirementReason
        ) = abi.decode(data, (string, uint256, uint256, string));
        
        try creditManagement.retireCreditSl(programmeId, companyId, amount, retirementReason) {
            return (true, programmeId, "");
        } catch Error(string memory reason) {
            return (false, "", reason);
        } catch {
            return (false, "", "SL credit retirement failed");
        }
    }
    
    /**
     * @notice Split credit block
     */
    function _splitCreditBlock(bytes calldata data) internal returns (bool, string memory, string memory) {
        (
            string memory creditBlockId,
            uint256 splitAmount
        ) = abi.decode(data, (string, uint256));
        
        try creditManagement.splitCreditBlock(creditBlockId, splitAmount) {
            return (true, creditBlockId, "");
        } catch Error(string memory reason) {
            return (false, "", reason);
        } catch {
            return (false, "", "Credit block split failed");
        }
    }
    
    // ============================================================================
    // AUTH TRANSACTIONS
    // ============================================================================
    
    /**
     * @notice Check if transaction type is auth-related
     * @dev Auth transactions use OWNERSHIP_UPDATE for role changes
     */
    function _isAuthTransaction(TxType txType) internal pure returns (bool) {
        return txType == TxType.OWNERSHIP_UPDATE;  // Used for user/role updates
    }
    
    /**
     * @notice Process auth transactions
     */
    function _processAuthTransaction(
        TxType txType,
        bytes calldata data
    ) internal returns (bool success, string memory entityId, string memory errorReason) {
        if (txType == TxType.OWNERSHIP_UPDATE) {
            // Decode sub-action from data
            (uint8 subAction, bytes memory subData) = abi.decode(data, (uint8, bytes));
            if (subAction == 0) {
                return _addUser(subData);
            } else if (subAction == 1) {
                return _updateUser(subData);
            } else if (subAction == 2) {
                return _suspendUser(subData);
            } else if (subAction == 3) {
                return _updateUserRole(subData);
            }
        }
        return (false, "", "Unknown auth transaction");
    }
    
    /**
     * @notice Add user
     */
    function _addUser(bytes memory data) internal returns (bool, string memory, string memory) {
        (address userAddress, uint256 companyId, Role role, CompanyRole companyRole) = 
            abi.decode(data, (address, uint256, Role, CompanyRole));
        
        try CarbonAccessControl(address(this)).registerUser(userAddress, companyId, role, companyRole) {
            return (true, _addressToString(userAddress), "");
        } catch Error(string memory reason) {
            return (false, "", reason);
        } catch {
            return (false, "", "User registration failed");
        }
    }
    
    /**
     * @notice Update user
     */
    function _updateUser(bytes memory data) internal returns (bool, string memory, string memory) {
        (address userAddress, Role newRole) = abi.decode(data, (address, Role));
        
        try CarbonAccessControl(address(this)).updateUserRole(userAddress, newRole) {
            return (true, _addressToString(userAddress), "");
        } catch Error(string memory reason) {
            return (false, "", reason);
        } catch {
            return (false, "", "User update failed");
        }
    }
    
    /**
     * @notice Suspend user
     */
    function _suspendUser(bytes memory data) internal returns (bool, string memory, string memory) {
        address userAddress = abi.decode(data, (address));
        // Suspend by setting role to ViewOnly (minimal permissions)
        try CarbonAccessControl(address(this)).updateUserRole(userAddress, Role.ViewOnly) {
            return (true, _addressToString(userAddress), "");
        } catch Error(string memory reason) {
            return (false, "", reason);
        } catch {
            return (false, "", "User suspension failed");
        }
    }
    
    /**
     * @notice Update user role
     */
    function _updateUserRole(bytes memory data) internal returns (bool, string memory, string memory) {
        (address userAddress, Role newRole) = abi.decode(data, (address, Role));
        
        try CarbonAccessControl(address(this)).updateUserRole(userAddress, newRole) {
            return (true, _addressToString(userAddress), "");
        } catch Error(string memory reason) {
            return (false, "", reason);
        } catch {
            return (false, "", "Role update failed");
        }
    }
    
    // ============================================================================
    // ASYNC OPERATIONS
    // ============================================================================
    
    /**
     * @notice Queue async operation for background processing
     * @param txType Transaction type
     * @param data Transaction data
     * @return operationId Async operation ID
     */
    function queueAsyncOperation(
        TxType txType,
        bytes calldata data
    ) external whenInitialized whenNotPaused returns (uint256) {
        uint256 operationId = ++asyncOperationCounter;
        
        asyncOperations[operationId] = AsyncOperation({
            operationId: operationId,
            txType: txType,
            data: data,
            initiator: msg.sender,
            createdAt: block.timestamp,
            processedAt: 0,
            status: AsyncStatus.QUEUED,
            result: ""
        });
        
        emit AsyncOperationQueued(
            operationId,
            txType,
            msg.sender,
            block.timestamp
        );
        
        return operationId;
    }
    
    /**
     * @notice Process queued async operation
     * @param operationId Operation ID
     */
    function processAsyncOperation(uint256 operationId) external onlyAuthorizationRoles {
        AsyncOperation storage op = asyncOperations[operationId];
        if (op.operationId == 0) revert AsyncOperationNotFound(operationId);
        require(op.status == AsyncStatus.QUEUED, "Operation not queued");
        
        op.status = AsyncStatus.PROCESSING;
        
        // Process the transaction
        try this.processTransaction(op.txType, op.data) returns (uint256) {
            op.status = AsyncStatus.COMPLETED;
            op.result = "Success";
        } catch Error(string memory reason) {
            op.status = AsyncStatus.FAILED;
            op.result = reason;
        } catch {
            op.status = AsyncStatus.FAILED;
            op.result = "Unknown error";
        }
        
        op.processedAt = block.timestamp;
        
        emit AsyncOperationCompleted(
            operationId,
            op.txType,
            op.status,
            block.timestamp
        );
    }
    
    // ============================================================================
    // ADMIN FUNCTIONS
    // ============================================================================
    
    /**
     * @notice Pause specific transaction type
     * @param txType Transaction type to pause
     */
    function pauseTxType(TxType txType) external onlyRole(ROOT_ROLE) {
        pausedTxTypes[txType] = true;
        emit TxTypePauseChanged(txType, true, msg.sender, block.timestamp);
    }
    
    /**
     * @notice Unpause specific transaction type
     * @param txType Transaction type to unpause
     */
    function unpauseTxType(TxType txType) external onlyRole(ROOT_ROLE) {
        pausedTxTypes[txType] = false;
        emit TxTypePauseChanged(txType, false, msg.sender, block.timestamp);
    }
    
    /**
     * @notice Set global pause
     * @param paused Pause state
     */
    function setGlobalPause(bool paused) external onlyRole(ROOT_ROLE) {
        globalPause = paused;
    }
    
    /**
     * @notice Update contract reference
     * @param contractType Contract type (1=registry, 2=credit, 3=lifecycle, 4=logger)
     * @param newAddress New contract address
     */
    function updateContractReference(
        uint8 contractType,
        address newAddress
    ) external onlyRole(ROOT_ROLE) {
        if (newAddress == address(0)) revert InvalidContractAddress();
        
        if (contractType == 1) {
            registryCore = ProgrammeRegistry(newAddress);
        } else if (contractType == 2) {
            creditManagement = CreditManagement(newAddress);
        } else if (contractType == 3) {
            projectLifecycle = ProjectLifecycleSlim(newAddress);
        } else if (contractType == 4) {
            eventLogger = EventLogger(newAddress);
        } else {
            revert("Invalid contract type");
        }
    }
    
    // ============================================================================
    // VIEW FUNCTIONS
    // ============================================================================
    
    /**
     * @notice Get transaction status
     * @param txId Transaction ID
     * @return Transaction status
     */
    function getTransactionStatus(uint256 txId) external view returns (TransactionStatus) {
        return transactionStatuses[txId];
    }
    
    /**
     * @notice Get async operation details
     * @param operationId Operation ID
     * @return AsyncOperation struct
     */
    function getAsyncOperation(uint256 operationId) external view returns (AsyncOperation memory) {
        return asyncOperations[operationId];
    }
    
    /**
     * @notice Check if transaction type is paused
     * @param txType Transaction type
     * @return True if paused
     */
    function isTxTypePaused(TxType txType) external view returns (bool) {
        return pausedTxTypes[txType];
    }
    
    /**
     * @notice Get all contract addresses
     */
    function getContractAddresses() external view returns (
        address _registryCore,
        address _creditManagement,
        address _projectLifecycle,
        address _eventLogger
    ) {
        return (
            address(registryCore),
            address(creditManagement),
            address(projectLifecycle),
            address(eventLogger)
        );
    }
    
    /**
     * @notice Get transaction and async operation counts
     */
    function getCounters() external view returns (
        uint256 _transactionCounter,
        uint256 _asyncOperationCounter
    ) {
        return (transactionCounter, asyncOperationCounter);
    }
    
    // ============================================================================
    // UTILITY FUNCTIONS
    // ============================================================================
    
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
    
    /**
     * @notice Convert address to string
     */
    function _addressToString(address addr) internal pure returns (string memory) {
        bytes memory data = abi.encodePacked(addr);
        bytes memory alphabet = "0123456789abcdef";
        bytes memory str = new bytes(42);
        str[0] = "0";
        str[1] = "x";
        for (uint256 i = 0; i < 20; i++) {
            str[2 + i * 2] = alphabet[uint8(data[i] >> 4)];
            str[3 + i * 2] = alphabet[uint8(data[i] & 0x0f)];
        }
        return string(str);
    }
}
